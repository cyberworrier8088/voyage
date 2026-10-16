# frozen_string_literal: true

module Review
  class ProjectsController < BaseController
    before_action :set_project, only: %i[show fetch_hours]

    throttle to: 6, within: 1.minute, only: :fetch_hours, by: -> { current_user.id },
             with: -> { redirect_to review_project_path(params[:id]), alert: "Easy now. Try again in a moment." }

    SORTS = %w[oldest newest most_hours fewest_hours].freeze
    GROUPS = %w[type ship].freeze
    SHIPS = %w[first reship].freeze
    LISTS = %w[tagged waiting flagged rejected approved].freeze

    def index
      tagged = tag_filtered(scope)
      @sort = params[:sort].presence_in(SORTS)
      @group = params[:group].presence_in(GROUPS)
      lists = {
        # Tagged submissions show only here, so the other lists never repeat them.
        "tagged" => tagged.submitted.assigned_to(current_user).order(:shipped_at),
        "waiting" => tagged.awaiting_review.not_assigned_to(current_user).not_skipped_by(current_user),
        # Visible to every reviewer, but only an admin can act on it.
        "flagged" => tagged.submitted.flagged.not_assigned_to(current_user),
        "rejected" => tagged.rejected.order(updated_at: :desc),
        "approved" => tagged.approved.order(updated_at: :desc)
      }
      @counts = lists.transform_values(&:count)
      @list = params[:list].presence_in(LISTS) || (@counts["tagged"].positive? ? "tagged" : "waiting")
      @projects = paginate(arranged(lists[@list]))
      @reship_ids = reship_ids(@projects)
      @returns_to_me = ReviewReturn.open.newest_first
                                   .joins(:hour_review)
                                   .where(hour_reviews: { reviewer_id: current_user.id })
                                   .includes(hour_review: { project: :user })
    end

    def show
      @decision = ReviewDecision.new(project: @project, reviewer: current_user)
      @events = @project.events.where(kind: Ui::TimelineComponent::KEPT_KINDS).includes(:actor)
      @last_reship_at = @project.events.where(kind: :reshipped).maximum(:created_at)
      @open_return = open_return_for(@project)
      @queue_position = @project.review_queue_position
      @queue_total = Project.awaiting_review.count if @queue_position
      @active_kind = params[:review_kind].presence_in(%w[comment approve reject flag unflag]) ||
                     (@project.decidable_by?(current_user) ? "approve" : "comment")
      @project.claim!(current_user) if @project.decidable_by?(current_user)
    end

    def fetch_hours
      snapshot = @project.current_ship_snapshot
      return redirect_to review_project_path(@project), alert: "This project has no ship to fetch hours for." if snapshot.nil?

      result = snapshot.fetch!
      if result.ok?
        redirect_to review_project_path(@project), notice: "Hackatime hours fetched."
      else
        redirect_to review_project_path(@project), alert: "Could not fetch: #{result.error}"
      end
    end

    private

    def scope
      Project.not_draft
             .includes(:user, :claimed_by, :assigned_reviewers, :hackatime_links,
                       { ship_snapshots: :check_run }, screenshot_attachment: AttachedMedia::DISPLAY_PRELOAD)
    end

    def set_project = @project = scope.find(params[:id])

    def tag_filtered(relation)
      @type_filter = params[:type].presence_in(Project.project_types.keys)
      @platform_filter = params[:platform].presence_in(Project::PLATFORMS.keys)
      @ship_filter = params[:ship].presence_in(SHIPS)
      @query = params[:q].to_s.strip.presence

      relation = relation.where(project_type: @type_filter) if @type_filter
      relation = relation.where("? = ANY (projects.platforms)", @platform_filter) if @platform_filter
      relation = relation.public_send(@ship_filter == "reship" ? :reshipped : :first_shipped) if @ship_filter
      relation = relation.matching(search_term(@query)) if @query
      relation
    end

    # With no sort chosen each list keeps its own order, under the grouping if any.
    def arranged(relation)
      return relation unless @sort || @group

      orders = [ group_order, sort_order ].compact
      orders += relation.order_values unless @sort
      relation.reorder(*orders, :id)
    end

    def group_order
      case @group
      when "type" then Arel.sql("projects.project_type ASC NULLS LAST")
      when "ship" then Arel.sql("#{Project.reship_sql} ASC")
      end
    end

    def sort_order
      case @sort
      when "oldest" then Arel.sql("projects.shipped_at ASC NULLS LAST")
      when "newest" then Arel.sql("projects.shipped_at DESC NULLS LAST")
      when "most_hours" then Arel.sql("#{Project::COUNTED_SECONDS_SQL} DESC")
      when "fewest_hours" then Arel.sql("#{Project::COUNTED_SECONDS_SQL} ASC")
      end
    end

    def reship_ids(*lists)
      ids = lists.flat_map { |list| list.map(&:id) }
      ProjectEvent.reshipped.where(project_id: ids).distinct.pluck(:project_id).to_set
    end

    # Shown to its reviewer and to admins; other reviewers see nothing.
    def open_return_for(project)
      found = ReviewReturn.open.joins(:hour_review)
                          .where(hour_reviews: { project_id: project.id })
                          .newest_first.first
      return nil if found.nil?

      found if admin? || found.hour_review.reviewer_id == current_user.id
    end
  end
end
