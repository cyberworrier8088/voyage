# frozen_string_literal: true

module Review
  # A reviewer's approve/reject answer to one devlog. Not a submission verdict:
  # answering every devlog is a prerequisite to deciding the submission (see
  # ReviewDecision), and doesn't move status or pay anything on its own.
  class DevlogsController < BaseController
    before_action :set_devlog

    def update
      if @devlog.user_id == current_user.id && !current_user.can_review_own_work?
        return refuse("You cannot review your own devlog.")
      end
      return refuse("That devlog has already been answered.") unless @devlog.pending?
      if note.to_s.length > Devlog::NOTE_MAX
        return refuse("A note on a devlog stops at #{Devlog::NOTE_MAX} characters.")
      end

      approving? ? approve_it : reject_it
    end

    # Only the last devlog answered, and only while undecided — see
    # Devlog#undoable?.
    def undo
      return refuse("That answer can no longer be undone.") unless @devlog.undoable?

      @devlog.unreview!
      done("Answer undone. The devlog is waiting again.")
    end

    private

    def set_devlog
      @project = review_project
      @devlog = @project.devlogs.find(params[:id])
    end

    def approving? = params[:verdict] == "approve"

    # Read defensively rather than with `dig`: `?devlog=whatever` would
    # otherwise dig into a String and answer with a 500 instead of a refusal.
    def note
      wrapper = params[:devlog]
      wrapper.is_a?(ActionController::Parameters) ? wrapper[:review_note] : nil
    end

    def approve_it
      @devlog.approve!(reviewer: current_user, note: note)
      done("Approved. Its coins land when the submission is approved.")
    end

    def reject_it
      return refuse("A devlog goes back with a reason, so the writer knows what was wrong.") if note.blank?

      @devlog.reject!(reviewer: current_user, note: note)
      done("Rejected, with your reason attached.")
    end

    # Redirects to the devlog's row (via anchor), not the top of the page.
    def done(message) = redirect_to back_to_the_row, notice: message

    def refuse(message) = redirect_to back_to_the_row, alert: message

    def back_to_the_row
      review_project_path(@project, anchor: @devlog&.event&.anchor)
    end
  end
end
