# frozen_string_literal: true

module Review
  # Escalating a submission to an admin, and an admin sending it back down.
  # Not a decision: status doesn't move, participant sees nothing. Only the
  # queue changes — flagged submissions move to the admins' list.
  class FlagsController < BaseController
    before_action :set_project
    before_action :require_admin!, only: :destroy

    def create
      if @project.flag!(actor: current_user, body: body)
        redirect_to review_project_path(@project),
                    notice: "Flagged. It's on the admins' list now."
      else
        redirect_to review_project_path(@project), alert: "A flag needs a reason."
      end
    end

    # Admin-only, same reason as deciding a flagged submission: otherwise the
    # overruled reviewer could put it right back.
    def destroy
      @project.unflag!(actor: current_user, body: body)
      redirect_to review_project_path(@project), notice: "Back in the standard queue."
    end

    private

    def set_project = @project = review_project

    def body = params.dig(:project_event, :body)
  end
end
