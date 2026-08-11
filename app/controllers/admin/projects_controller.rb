# frozen_string_literal: true

module Admin
  class ProjectsController < BaseController
    before_action :set_project, only: %i[show edit update destroy]

    def index
      @projects = Project.newest_first.includes(:user, :hackatime_links, screenshot_attachment: :blob)

      if params[:q].present?
        term = "%#{ActiveRecord::Base.sanitize_sql_like(params[:q].to_s.strip)}%"
        @projects = @projects.joins(:user)
                             .where("projects.title LIKE :t OR users.email LIKE :t OR users.name LIKE :t", t: term)
      end
    end

    def show
    end

    def edit
    end

    def update
      # Admins are the review path, so they can correct a submission after the
      # round closes. Participants cannot — see Project#submissions_must_be_unlocked.
      @project.bypass_submission_lock = true

      if @project.update(project_params)
        redirect_to admin_project_path(@project), notice: "Submission updated."
      else
        render :edit, status: :unprocessable_content
      end
    end

    def destroy
      @project.destroy!
      redirect_to admin_projects_path, notice: "Submission deleted.", status: :see_other
    end

    private

    def set_project = @project = Project.includes(:user, :hackatime_links).find(params[:id])

    def project_params
      params.expect(project: [ :title, :description, :screenshot, :repo_url, :demo_url ])
    end
  end
end
