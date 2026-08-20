# frozen_string_literal: true

module Review
  # Escalating a submission to an admin, and an admin sending it back down.
  #
  # Not a decision: the status does not move and the participant is told
  # nothing. What changes is the queue it sits in, since flagged submissions
  # leave the standard one for the admins' list, and who is allowed to finish it.
  class FlagsController < BaseController
    before_action :set_project
    before_action :require_admin!, only: :destroy

    def create
      if @project.flag!(actor: current_user, body: body)
        redirect_to review_project_path(@project),
                    notice: "Flagged. It has left the queue for the admins' list."
      else
        redirect_to review_project_path(@project), alert: "A flag needs a reason."
      end
    end

    # Only an admin can undo one, for the same reason only an admin can decide
    # a flagged submission: otherwise the reviewer who was overruled can put it
    # straight back.
    def destroy
      @project.unflag!(actor: current_user, body: body)
      redirect_to review_project_path(@project), notice: "Back in the standard queue."
    end

    private

    def set_project = @project = Project.where.not(status: :draft).find(params[:project_id])

    def body = params.dig(:project_event, :body)
  end
end
