# frozen_string_literal: true

module Admin
  class ProjectsController < BaseController
    throttle to: 120, within: 1.minute, only: %i[index], by: -> { current_user.id },
             with: -> { head :too_many_requests }

    include HackatimeProjects

    before_action :set_project, only: %i[show edit update destroy restore]
    before_action :set_available_hackatime_projects, only: %i[edit update]

    def index
      @projects = Project.including_deleted.newest_first
                         .includes(:user, :hackatime_links, screenshot_attachment: AttachedMedia::DISPLAY_PRELOAD)
      @projects = attention_filtered(@projects, params[:filter])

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
      # Admins can correct a submission after the round closes; participants can't.
      @project.bypass_submission_lock = true

      if @project.update(project_params)
        HackatimeRefreshJob.perform_later(@project.id) if @project.user.hackatime_connected?
        if @project.submitted?
          @project.current_ship_snapshot&.relink!(@project.hackatime_links.reload.map(&:hackatime_project_name))
        end
        redirect_to admin_project_path(@project), notice: "Submission updated."
      else
        render :edit, status: :unprocessable_content
      end
    end

    def destroy
      reason = params[:reason].to_s.strip
      if reason.empty?
        return redirect_to admin_project_path(@project), status: :see_other,
                                                         alert: "Write down why you're deleting it."
      end

      if @project.delete_by!(actor: current_user, reason: reason)
        AdminAction.record(actor: current_user, target: @project, action: "project.deleted",
                           changes: { "reason" => reason })
        redirect_to admin_projects_path, status: :see_other,
                    notice: "Taken down. Still here, marked deleted."
      else
        # Only reachable for an approved submission, which nobody can delete.
        redirect_to admin_project_path(@project), status: :see_other,
                    alert: "An approved submission cannot be deleted."
      end
    end

    def restore
      if @project.restore_by!(actor: current_user)
        AdminAction.record(actor: current_user, target: @project, action: "project.restored")
      end
      redirect_to admin_project_path(@project), status: :see_other,
                  notice: "Submission restored."
    end

    private

    def attention_filtered(projects, filter)
      case filter
      when "integrity_failed" then projects.kept.integrity_failed
      when "payout_held" then projects.kept.approved.where(released_at: nil)
      when "flagged" then projects.kept.where.not(flagged_at: nil)
      when "deleted" then projects.where.not(deleted_at: nil)
      else projects
      end
    end

    def set_project
      @project = Project.including_deleted.includes(:user, :hackatime_links).find(params[:id])
    end

    def set_available_hackatime_projects
      @available_hackatime_projects = available_hackatime_projects(@project.user)
    end
  end
end
