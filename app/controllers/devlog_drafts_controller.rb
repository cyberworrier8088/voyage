# frozen_string_literal: true

class DevlogDraftsController < ApplicationController
  def update
    project = current_user.projects.find(params[:project_id])
    attrs = params.require(:devlog).permit(:body, :link)

    if attrs.values_at(:body, :link).all?(&:blank?) && !project.devlog_draft&.media&.attached?
      project.devlog_draft&.destroy
      head :no_content
    elsif save(project, attrs)
      head :no_content
    else
      head :unprocessable_content
    end
  end

  private

  # Two tabs can create the first draft at once; the unique index lets only one win, so the loser updates it.
  def save(project, attrs)
    (project.reload_devlog_draft || project.build_devlog_draft).update(attrs)
  rescue ActiveRecord::RecordNotUnique
    project.reload_devlog_draft&.update(attrs)
  end
end
