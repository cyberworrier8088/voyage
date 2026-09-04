# frozen_string_literal: true

module Review
  class ProjectsController < BaseController
    before_action :set_project, only: :show

    # Each list paginates on its own param so stepping through one list
    # doesn't reset another.
    def index
      # The tag filter narrows every list on the page, not just the queue, so
      # the counts up top still add up to what is shown.
      tagged = tag_filtered(scope)
      @queue = paginate(tagged.awaiting_review)
      # Visible to every reviewer, but only an admin can act on it.
      @flagged = paginate(tagged.submitted.flagged, param: :flagged_page)
      @returned = paginate(tagged.rejected.order(updated_at: :desc), param: :returned_page)
      @approved = paginate(tagged.approved.order(updated_at: :desc), param: :approved_page)
      # An admin sent these back for a better justification; the approval stands.
      @returns_to_me = ReviewReturn.open.newest_first
                                   .joins(:hour_review)
                                   .where(hour_reviews: { reviewer_id: current_user.id })
                                   .includes(hour_review: { project: :user })
    end

    def show
      @decision = ReviewDecision.new(project: @project, reviewer: current_user)
      @events = @project.events.includes(:actor)
      @open_return = open_return_for(@project)
      # Defaults to comment: without JS, a GET form round-trips the choice here.
      @active_kind = params[:review_kind].presence_in(%w[comment approve reject flag unflag]) || "comment"
    end

    private

    def scope
      Project.not_draft
             .includes(:user, :hackatime_links, screenshot_attachment: :blob)
    end

    def set_project = @project = scope.find(params[:id])

    # `type` and `platform` from the filter form; an unknown value is ignored
    # rather than 404ing a bookmarked URL. Both exposed for the view to echo.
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
