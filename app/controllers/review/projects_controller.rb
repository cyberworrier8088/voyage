# frozen_string_literal: true

module Review
  class ProjectsController < BaseController
    before_action :set_project, only: :show

    # Three lists rather than one filtered table: what is waiting, what has been
    # rejected and not yet reshipped, and what is done. A reviewer opening this
    # page is nearly always here for the first one, so it comes first and the
    # others are the record.
    # Each list pages on a parameter of its own, so stepping through the
    # rejected pile does not throw a reviewer back to the top of the queue.
    def index
      @queue = paginate(scope.awaiting_review)
      # Out of the standard queue and into this one. Every reviewer sees it, so
      # nobody wonders where a submission they flagged went, but only an admin
      # can decide anything in it.
      @flagged = paginate(scope.submitted.flagged, param: :flagged_page)
      @returned = paginate(scope.rejected.order(updated_at: :desc), param: :returned_page)
      @approved = paginate(scope.approved.order(updated_at: :desc), param: :approved_page)
    end

    def show
      @decision = ReviewDecision.new(project: @project, reviewer: current_user)
      # The whole history, internal entries included. This page is reviewers only.
      @events = @project.events.includes(:actor)
      # Which form the dropdown at the bottom opens on. A comment is the one
      # thing a reviewer can always leave, so it is the one that costs nothing
      # to land on. With JavaScript the dropdown swaps panes in place; without
      # it, the dropdown's little GET form lands back here with the choice.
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
