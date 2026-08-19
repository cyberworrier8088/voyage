# frozen_string_literal: true

module Review
  # Comments on a submission, at any point in its life. A reviewer can leave one
  # before deciding, after deciding, or on someone else's decision. The review
  # history is a conversation, not a form that closes.
  #
  # Two audiences, one control: `internal` decides whether the participant ever
  # sees it. That checkbox is the sharpest edge in this panel, so the form
  # defaults to internal and says plainly what "shared" means.
  class CommentsController < BaseController
    def create
      project = Project.where.not(status: :draft).find(params[:project_id])
      body = params.dig(:project_event, :body)
      internal = ActiveModel::Type::Boolean.new.cast(params.dig(:project_event, :internal))

      event = project.events.new(actor: current_user, kind: :commented, body: body,
                                 visibility: internal ? :internal : :shared)

      if event.save
        redirect_to review_project_path(project), notice: notice_for(event)
      else
        redirect_to review_project_path(project), alert: "A comment needs something in it."
      end
    end

    private

    def notice_for(event)
      if event.internal?
        "Internal note added. The participant cannot see it."
      else
        "Comment added, and it is visible to the participant."
      end
    end
  end
end
