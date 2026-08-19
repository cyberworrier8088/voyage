# frozen_string_literal: true

module Review
  # Escalating a submission to an admin.
  #
  # Not a decision: the submission stays in the queue and nothing about its
  # status changes. It records that a reviewer wants a second pair of eyes,
  # which is why it is always internal — the participant is not the audience.
  class FlagsController < BaseController
    def create
      project = Project.where.not(status: :draft).find(params[:project_id])
      event = project.events.new(actor: current_user, kind: :flagged,
                                 visibility: :internal,
                                 body: params.dig(:project_event, :body))

      if event.save
        redirect_to review_project_path(project), notice: "Flagged for an admin."
      else
        redirect_to review_project_path(project), alert: "A flag needs a reason."
      end
    end
  end
end
