# frozen_string_literal: true

module Review
  # Not a submission verdict: answering a devlog doesn't move status or pay anything on its own.
  class DevlogsController < BaseController
    before_action :set_devlog

    def update
      if @devlog.user_id == current_user.id && !current_user.can_review_own_work?
        return refuse("You can't review your own devlog.")
      end
      return refuse("That devlog has already been reviewed.") unless @devlog.pending?
      unless @project.decidable?
        return refuse("Devlogs are reviewed with the submission. This one waits until the project is shipped again.")
      end
      return refuse("This submission is flagged. An admin reviews its devlogs.") unless @project.decidable_by?(current_user)
      if note.to_s.length > Devlog::NOTE_MAX
        return refuse("Devlog comments can only be #{Devlog::NOTE_MAX} characters.")
      end

      approving? ? approve_it : reject_it
    end

    def undo
      return refuse("This devlog comment can no longer be undone.") unless @devlog.undoable?
      return refuse("Only the reviewer who left the devlog comment can undo it.") unless admin? || @devlog.reviewer_id == current_user.id

      @devlog.unreview!
      done("Devlog comment undone.")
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
      Notices.devlog(@devlog, approved: true, note: note) if @devlog.approve!(reviewer: current_user, note: note)
      done("Approved.")
    end

    def reject_it
      return refuse("A reason is required for a devlog rejection.") if note.blank?

      @devlog.reject!(reviewer: current_user, note: note)
      done("Rejected.")
    end

    def done(message) = redirect_to back_to_the_row, notice: message

    def refuse(message) = redirect_to back_to_the_row, alert: message

    def back_to_the_row
      review_project_path(@project, anchor: @devlog&.event&.anchor)
    end
  end
end
