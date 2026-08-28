# frozen_string_literal: true

module Admin
  class ProjectsController < BaseController
    # Keyed by admin id, not IP, to bound a compromised session rather than shared reading traffic.
    throttle to: 120, within: 1.minute, only: %i[index], by: -> { current_user.id },
             with: -> { head :too_many_requests }

    include HackatimeProjects

    before_action :set_project, only: %i[show edit update destroy restore]
    before_action :set_available_hackatime_projects, only: %i[edit update]

    def index
      # Only place that includes soft-deleted projects; elsewhere uses Project's default scope.
      @projects = Project.including_deleted.newest_first
                         .includes(:user, :hackatime_links, screenshot_attachment: :blob)

      if params[:q].present?
        @projects = @projects.joins(:user).where(
          "projects.title ILIKE :t OR users.email ILIKE :t OR users.name ILIKE :t",
          t: search_term(params[:q])
        )
      end

      @projects = paginate(@projects, per: 50)
    end

    def show
    end

    def edit
    end

    def update
      # Admins can correct a submission after the round closes; participants can't. See Project#submissions_must_be_unlocked.
      @project.bypass_submission_lock = true

      if @project.update(project_params)
        HackatimeRefreshJob.perform_later(@project.id) if @project.user.hackatime_connected?
        redirect_to admin_project_path(@project), notice: "Submission updated."
      else
        render :edit, status: :unprocessable_content
      end
    end

    # Soft-deletes (marks deleted, does not destroy the row); see Project#delete_by!.
    def destroy
      if @project.delete_by!(actor: current_user, reason: params[:reason])
        redirect_to admin_projects_path, status: :see_other,
                    notice: "Taken down. Still here, marked deleted."
      else
        # Only reachable for an approved submission, which nobody can delete.
        redirect_to admin_project_path(@project), status: :see_other,
                    alert: "An approved submission cannot be deleted."
      end
    end

    def restore
      @project.restore_by!(actor: current_user)
      redirect_to admin_project_path(@project), status: :see_other,
                  notice: "Submission restored."
    end

    private

    def set_project
      @project = Project.including_deleted.includes(:user, :hackatime_links).find(params[:id])
    end

    # The project owner's Hackatime projects, not the admin's own.
    def set_available_hackatime_projects
      @available_hackatime_projects = available_hackatime_projects(@project.user)
    end
  end
end
