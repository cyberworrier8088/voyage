# frozen_string_literal: true

module Review
  # A reviewer's answer to one devlog. One action for both answers, because they
  # are one form differing only in what they have to say: a rejection carries a
  # reason and an approval does not have to.
  #
  # Deliberately not a verdict on the submission. Answering every devlog written
  # since the last ship is what a reviewer has to finish *before* they can
  # decide it (see ReviewDecision), and none of it moves the submission's own
  # status or pays anything on its own.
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

    # Back to unanswered, so the reviewer can answer it again. Only the last
    # devlog answered on this submission and only while it is undecided, both
    # of which Devlog#undoable? judges.
    def undo
      return refuse("That answer can no longer be taken back.") unless @devlog.undoable?

      @devlog.unreview!
      done("Answer taken back. The devlog is waiting again.")
    end

    private

    def set_devlog
      @project = Project.where.not(status: :draft).find(params[:project_id])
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

    # The reason is not optional, for the same reason a rejected submission's is
    # not: the participant reads this and nothing else explains it.
    def reject_it
      return refuse("A devlog goes back with a reason, so the writer knows what was wrong.") if note.blank?

      @devlog.reject!(reviewer: current_user, note: note)
      done("Rejected, with your reason attached.")
    end

    # Back to the devlog's own row rather than the top of the page. A reviewer
    # working down a round of twenty answers one and is put back where they
    # were, not at the heading above all of them.
    def done(message) = redirect_to back_to_the_row, notice: message

    def refuse(message) = redirect_to back_to_the_row, alert: message

    def back_to_the_row
      review_project_path(@project, anchor: @devlog&.event&.anchor)
    end
  end
end
