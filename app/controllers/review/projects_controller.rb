# frozen_string_literal: true

module Review
  class ProjectsController < BaseController
    before_action :set_project, only: :show

    # Three lists rather than one filtered table: what is waiting, what has been
    # sent back and not yet reshipped, and what is done. A reviewer opening this
    # page is nearly always here for the first one, so it comes first and the
    # others are the record.
    def index
      @queue = scope.awaiting_review
      # Out of the standard queue and into this one. Every reviewer sees it, so
      # nobody wonders where a submission they flagged went, but only an admin
      # can decide anything in it.
      @flagged = scope.submitted.flagged
      @returned = scope.rejected.order(updated_at: :desc)
      @approved = scope.approved.order(updated_at: :desc).limit(50)
    end

    def show
      @decision = ReviewDecision.new(project: @project, reviewer: current_user)
      # The whole history, internal entries included. This is the reviewers' room.
      @events = @project.events.includes(:actor)
      # Which form the dropdown at the bottom opens on. A comment is the one
      # thing a reviewer can always leave, so it is the one that costs nothing
      # to land on.
      @active_kind = "comment"
    end

    private

    # Drafts are nobody's business but their owner's: a submission enters this
    # panel when it is shipped, not when it is started. `show` is scoped the
    # same way, so a draft's id cannot be guessed into view.
    def scope
      Project.where.not(status: :draft)
             .includes(:user, :hackatime_links, screenshot_attachment: :blob)
    end

    def set_project = @project = scope.find(params[:id])
  end
end
