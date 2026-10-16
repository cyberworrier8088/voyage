# frozen_string_literal: true

# Skipping the practice project form still makes the project, so the walkthrough carries on to shipping and the shop.
class TutorialProjectsController < ApplicationController
  def create
    return redirect_to projects_path, alert: settings.default_locked_message if submissions_locked?
    return redirect_to projects_path, alert: ProjectsController::AGED_OUT_MESSAGE unless current_user.can_start_projects?

    project = current_user.tutorial_project
    unless project
      return redirect_to new_project_path unless current_user.needs_tutorial_project?

      project = current_user.projects.new(Project::TUTORIAL_FIELDS.merge(tutorial: true))
      project.attach_tutorial_screenshot
      project.save!(context: :the_work)
    end

    redirect_to project, notice: "Saved. Press Ship to finish the tutorial."
  end
end
