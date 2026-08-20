# frozen_string_literal: true

module Admin
  class ProjectsController < BaseController
    # Keyed by admin rather than by IP: the list carries every account in the
    # programme, and a session somebody else is holding is the case this bounds.
    # Well above what reading the page and searching it takes.
    throttle to: 120, within: 1.minute, only: %i[index], by: -> { current_user.id },
             with: -> { head :too_many_requests }

    include HackatimeProjects

    before_action :set_project, only: %i[show edit update destroy restore]
    before_action :set_available_hackatime_projects, only: %i[edit update]

    def index
      # The one area that sees what has been taken down. Everywhere else reads
      # through `Project`'s default scope and cannot see a deleted row at all.
      @projects = Project.including_deleted.newest_first
                         .includes(:user, :hackatime_links, screenshot_attachment: :blob)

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
      # round closes. Participants cannot; see Project#submissions_must_be_unlocked.
      @project.bypass_submission_lock = true

      if @project.update(project_params)
        # The links decide what the hours are, so a changed set is worth
        # nothing until it has been counted.
        Hackatime::Refresher.call(@project) if @project.user.hackatime_connected?
        redirect_to admin_project_path(@project), notice: "Submission updated."
      else
        render :edit, status: :unprocessable_content
      end
    end

    # Named `destroy` because it is the route the table's delete button posts to
    # and REST has one verb for this. What it does is take the submission down
    # and keep it: see Project#delete_by!.
    def destroy
      if @project.delete_by!(actor: current_user, reason: params[:reason])
        redirect_to admin_projects_path, status: :see_other,
                    notice: "Submission taken down. It is still here, marked deleted."
      else
        # The only way to land here is an approved submission, which cannot be
        # taken down by anyone. Say which rule refused rather than "failed".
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

    # The owner's Hackatime projects, not the admin's. An admin has no reason
    # to have logged time against somebody else's submission.
    def set_available_hackatime_projects
      @available_hackatime_projects = available_hackatime_projects(@project.user)
    end

    def project_params
      params.expect(project: [ :title, :description, :screenshot, :repo_url, :demo_url,
                               { hackatime_project_names: [] } ]).then do |permitted|
        names = hackatime_names_from(permitted)
        permitted.merge(hackatime_links_attributes: hackatime_links_attributes_for(names, project: @project))
      end
    end
  end
end
