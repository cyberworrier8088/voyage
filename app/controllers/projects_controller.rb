# frozen_string_literal: true

class ProjectsController < ApplicationController
  before_action :set_project, only: %i[show edit update destroy refresh]
  before_action :block_when_locked, only: %i[new create edit update destroy]

  def index
    @projects = current_user.projects.newest_first.includes(:hackatime_links, screenshot_attachment: :blob)
    @available_hackatime_projects = available_hackatime_projects
  end

  def show
  end

  def new
    @project = current_user.projects.new
    @project.hackatime_links.build
    @available_hackatime_projects = available_hackatime_projects
  end

  def create
    @project = current_user.projects.new(project_params)

    if @project.save
      Hackatime::Refresher.call(@project) if current_user.hackatime_connected?
      redirect_to @project, notice: "Submission received."
    else
      @available_hackatime_projects = available_hackatime_projects
      render :new, status: :unprocessable_content
    end
  end

  def edit
    @available_hackatime_projects = available_hackatime_projects
  end

  def update
    if @project.update(project_params)
      Hackatime::Refresher.call(@project) if current_user.hackatime_connected?
      redirect_to @project, notice: "Submission updated."
    else
      @available_hackatime_projects = available_hackatime_projects
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    @project.destroy!
    redirect_to projects_path, notice: "Submission withdrawn.", status: :see_other
  end

  # Pull fresh Hackatime numbers on demand. Never called during a render.
  def refresh
    result = Hackatime::Refresher.call(@project)

    if result.ok?
      redirect_to @project, notice: "Hackatime time refreshed."
    else
      redirect_to @project, alert: "Could not refresh: #{result.error}"
    end
  end

  private

  # Scoping through `current_user` is the whole authorization story here: a
  # project belonging to someone else is simply not found.
  def set_project
    @project = current_user.projects.find(params[:id])
  end

  def project_params
    params.expect(project: [ :title, :description, :screenshot, :repo_url, :demo_url,
                             { hackatime_project_names: [] } ]).then do |permitted|
      names = Array(permitted.delete(:hackatime_project_names)).map { |n| n.to_s.strip }.reject(&:blank?).uniq
      permitted.merge(hackatime_links_attributes: hackatime_links_attributes_for(names))
    end
  end

  # The form submits a flat list of checked names. Translate that into
  # nested-attributes: keep the links that survived (so cached seconds are not
  # thrown away), destroy the ones that were unchecked, build the new ones.
  def hackatime_links_attributes_for(names)
    existing = @project&.persisted? ? @project.hackatime_links.index_by(&:hackatime_project_name) : {}

    kept = names.map do |name|
      if (link = existing[name])
        { id: link.id, hackatime_project_name: name }
      else
        { hackatime_project_name: name }
      end
    end

    removed = existing.except(*names).values.map { |link| { id: link.id, _destroy: "1" } }

    kept + removed
  end

  # Names the user can choose from, straight off Hackatime. Returns [] rather
  # than raising when Hackatime is unreachable — the form still works, it just
  # falls back to free text.
  def available_hackatime_projects
    return [] unless current_user.hackatime_connected?

    Hackatime::Client.new(current_user.hackatime_access_token)
                     .projects(start_date: current_user.counting_start_on)
  rescue Hackatime::Client::Error => e
    Rails.logger.warn("Could not list Hackatime projects: #{e.message}")
    []
  end

  def block_when_locked
    return unless submissions_locked?

    redirect_to projects_path, alert: settings.default_locked_message
  end
end
