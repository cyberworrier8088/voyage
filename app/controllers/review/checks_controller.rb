# frozen_string_literal: true

module Review
  class ChecksController < BaseController
    before_action :set_project

    throttle to: 6, within: 1.minute, only: :create, by: -> { current_user.id },
             with: -> { redirect_to review_project_checks_path(params[:project_id]), alert: "Easy now. Try again in a moment." }

    def show
      @run = @project.check_runs.newest_first.first
    end

    def create
      run = @project.check_runs.newest_first.first
      ProjectCheckRun.start!(@project) unless run&.in_progress? && run.matches?(@project)
      redirect_to review_project_checks_path(@project), notice: "Checks started. Refresh in a few seconds."
    end

    private

    def set_project
      @project = Project.includes(:user).find(params[:project_id])
    end
  end
end
