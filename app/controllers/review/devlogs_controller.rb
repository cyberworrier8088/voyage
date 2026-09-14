# frozen_string_literal: true

module Review
  # Not a submission verdict: answering a devlog doesn't move status or pay anything on its own.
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

    def undo
      return refuse("That answer can no longer be undone.") unless @devlog.undoable?
      return refuse("Only the reviewer who answered it can undo it.") unless admin? || @devlog.reviewer_id == current_user.id

      @devlog.unreview!
      done("Answer undone. The devlog is waiting again.")
    end

    private

    def set_devlog
      @project = review_project
      @devlog = @project.devlogs.find(params[:id])
    end

    def approving? = params[:verdict] == "approve"

    # Read defensively rather than with `dig`: `?devlog=whatever` would dig into a String and 500.
    def note
      wrapper = params[:devlog]
      wrapper.is_a?(ActionController::Parameters) ? wrapper[:review_note] : nil
    end

    def approve_it
      @devlog.approve!(reviewer: current_user, note: note)
      done("Approved. Its coins land when the submission is approved.")
    end

    def reject_it
      return refuse("Rejecting a devlog needs a reason, so the writer knows what was wrong.") if note.blank?

      @devlog.reject!(reviewer: current_user, note: note)
      done("Rejected, with your reason attached.")
    end

    def done(message) = redirect_to back_to_the_row, notice: message

    def refuse(message) = redirect_to back_to_the_row, alert: message

    def back_to_the_row
      review_project_path(@project, anchor: @devlog&.event&.anchor)
    end
  end
end
