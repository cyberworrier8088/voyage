# frozen_string_literal: true

class ProjectChecksController < ApplicationController
  before_action :set_project

  throttle to: 6, within: 1.minute, only: :create, by: -> { current_user.id },
           with: -> { redirect_to project_checks_path(params[:project_id]) }

  def show
    @run = ProjectCheckRun.reusable_for(@project)
    render layout: false
  end

  def create
    run = ProjectCheckRun.reusable_for(@project) unless params[:rerun]
    ProjectCheckRun.start!(@project) if run.nil? || (params[:rerun] && !run.in_progress?)
    redirect_to project_checks_path(@project)
  end

  private

  # Scoping through current_user is the whole authorization story here.
  def set_project
    @project = current_user.projects.find(params[:project_id])
  end
end
