# frozen_string_literal: true

module Review
  # `internal` decides whether the participant ever sees a comment; the form defaults it to internal
  # since that's the easy mistake to make.
  class CommentsController < BaseController
    def create
      project = review_project
      body = params.dig(:project_event, :body)
      flag = params.dig(:project_event, :internal)
      internal = flag.nil? || ActiveModel::Type::Boolean.new.cast(flag)

      event = project.events.new(actor: current_user, kind: :commented, body: body,
                                 visibility: internal ? :internal : :shared)

      if event.save
        Notices.unified_message(project.user, text: event.body, project: project, to_reviewer: false) if event.shared?
        redirect_to review_project_path(project), notice: notice_for(event)
      else
        redirect_to review_project_path(project), alert: "Comment can't be empty."
      end
    end

    private

    def notice_for(event)
      if event.internal?
        "Internal comment added."
      else
        "Public comment added."
      end
    end
  end
end
