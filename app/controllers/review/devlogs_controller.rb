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

      approving? ? count_it : send_it_back
    end

    private

    def set_devlog
      @project = Project.where.not(status: :draft).find(params[:project_id])
      @devlog = @project.devlogs.find(params[:id])
    end

    def approving? = params[:verdict] == "approve"

    def note = params.dig(:devlog, :review_note)

    def count_it
      @devlog.approve!(reviewer: current_user, note: note)
      done("Counted. Its coins land when the submission is approved.")
    end

    # The reason is not optional, for the same reason a rejected submission's is
    # not: the participant reads this and nothing else explains it.
    def send_it_back
      return refuse("A devlog goes back with a reason, so the writer knows what was wrong.") if note.blank?

      @devlog.reject!(reviewer: current_user, note: note)
      done("Sent back with your reason attached.")
    end

    def done(message) = redirect_to review_project_path(@project), notice: message

    def refuse(message) = redirect_to review_project_path(@project), alert: message
  end
end
