# frozen_string_literal: true

module Review
  # `internal` decides whether the participant ever sees a comment; the form
  # defaults it to internal since that's the easy mistake to make.
  class CommentsController < BaseController
    def create
      project = review_project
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
