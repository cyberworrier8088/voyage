# frozen_string_literal: true

module Review
  class ProjectsController < BaseController
    before_action :set_project, only: %i[show fetch_hours]

    throttle to: 6, within: 1.minute, only: :fetch_hours, by: -> { current_user.id },
             with: -> { redirect_to review_project_path(params[:id]), alert: "Easy now. Try again in a moment." }

    def index
      tagged = tag_filtered(scope)
      # Submissions tagged for this reviewer come first, and only here, so the
      # lists below never repeat them.
      @assigned_to_me = paginate(tagged.submitted.assigned_to(current_user).order(:shipped_at),
                                 param: :tagged_page)
      @queue = paginate(tagged.awaiting_review.not_assigned_to(current_user))
      # Visible to every reviewer, but only an admin can act on it.
      @flagged = paginate(tagged.submitted.flagged.not_assigned_to(current_user), param: :flagged_page)
      @returned = paginate(tagged.rejected.order(updated_at: :desc), param: :returned_page)
      @approved = paginate(tagged.approved.order(updated_at: :desc), param: :approved_page)
      @returns_to_me = ReviewReturn.open.newest_first
                                   .joins(:hour_review)
                                   .where(hour_reviews: { reviewer_id: current_user.id })
                                   .includes(hour_review: { project: :user })
    end

    def show
      @decision = ReviewDecision.new(project: @project, reviewer: current_user)
      @events = @project.events.includes(:actor)
      @last_reship_at = @project.events.where(kind: :reshipped).maximum(:created_at)
      @open_return = open_return_for(@project)
      @active_kind = params[:review_kind].presence_in(%w[comment approve reject flag unflag]) ||
                     (@project.decidable_by?(current_user) ? "approve" : "comment")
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
             .includes(:user, :assigned_reviewers, :hackatime_links, screenshot_attachment: AttachedMedia::DISPLAY_PRELOAD)
    end

    def set_project = @project = scope.find(params[:id])

    def tag_filtered(relation)
      @type_filter = params[:type].presence_in(Project.project_types.keys)
      @platform_filter = params[:platform].presence_in(Project::PLATFORMS.keys)

      relation = relation.where(project_type: @type_filter) if @type_filter
      relation = relation.where("? = ANY (projects.platforms)", @platform_filter) if @platform_filter
      relation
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
