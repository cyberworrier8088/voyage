# frozen_string_literal: true

module Review
  class ProjectsController < BaseController
    before_action :set_project, only: :show

    # Each list paginates on its own param so stepping through one list
    # doesn't reset another.
    def index
      @queue = paginate(scope.awaiting_review)
      # Visible to every reviewer, but only an admin can act on it.
      @flagged = paginate(scope.submitted.flagged, param: :flagged_page)
      @returned = paginate(scope.rejected.order(updated_at: :desc), param: :returned_page)
      @approved = paginate(scope.approved.order(updated_at: :desc), param: :approved_page)
    end

    def show
      @decision = ReviewDecision.new(project: @project, reviewer: current_user)
      @events = @project.events.includes(:actor)
      # Defaults to comment: without JS, a GET form round-trips the choice here.
      @active_kind = params[:review_kind].presence_in(%w[comment approve reject flag unflag]) || "comment"
    end

    private

    def scope
      Project.not_draft
             .includes(:user, :hackatime_links, screenshot_attachment: :blob)
    end

    def set_project = @project = scope.find(params[:id])
  end
end
