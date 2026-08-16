# frozen_string_literal: true

class ProjectsController < ApplicationController
  before_action :set_project, only: %i[show edit update destroy refresh ship]
  before_action :block_when_locked, only: %i[new create edit update destroy ship]
  before_action :require_owner_editable!, only: %i[edit update destroy]

  def index
    @projects = current_user.projects.newest_first.includes(:hackatime_links, screenshot_attachment: :blob)
    @available_hackatime_projects = available_hackatime_projects
  end

  # The middle leg of the walkthrough belongs to somebody who has just made
  # their first project and has not been shown round yet. `projects.count` and
  # not `first_project?`: by now the project is saved, so one is the number
  # that means "this is the one they just made".
  def show
    @tour = current_user.tour_seen_at.nil? && current_user.projects.count == 1
  end

  def new
    @project = current_user.projects.new(title: suggested_title)
    @project.hackatime_links.build
    @first = first_project?
    @idea = idea_answer
    @ready = ready_to_start?
    @gate = @first && !@ready
    @available_hackatime_projects = available_hackatime_projects
  end

  def create
    @project = current_user.projects.new(project_params)
    # Read before the save, or a successful create makes every project look
    # like a second one.
    first = first_project?

    # `:the_work` judges a first project on the title and the description alone.
    # The screenshot is still required to ship, so nothing reaches a reviewer
    # without one; it is only not required to begin.
    if @project.save(context: first ? :the_work : nil)
      Hackatime::Refresher.call(@project) if current_user.hackatime_connected?
      # A new submission is a draft. Nothing reaches a reviewer until its owner
      # says it is ready, so the wording here has to make the second step
      # obvious rather than implying the work is done.
      #
      # Both go to the project page. A first one lands there with the middle
      # leg of the walkthrough waiting on it, which is what carries them on to
      # the map; see `Ui::TourComponent::SHOW_STEPS`.
      if first
        redirect_to @project,
                    notice: "Saved. It is yours now. Build it, and ship it here when it is finished."
      else
        redirect_to @project, notice: "Draft saved. Ship it when it is ready for review."
      end
    else
      @first = first
      # Past the gate by definition: they have already answered it and typed
      # something. Asking again on a failed save would throw the answer away.
      @idea = idea_answer || "yes"
      @ready = first
      @gate = false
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

  # Handing in, and handing in again after a rejection. The model decides
  # whether that is allowed and writes the trail entry; this only has to say so.
  def ship
    if @project.ship!(actor: current_user)
      redirect_to @project, notice: "Shipped. A reviewer will take it from here."
    else
      redirect_to @project, alert: "That submission is already with the reviewers."
    end
  rescue ActiveRecord::RecordInvalid => e
    # Most likely a submission that no longer passes its own validations, e.g.
    # the round closed between the page rendering and the button being pressed.
    redirect_to @project, alert: e.record.errors.full_messages.to_sentence
  end

  # Pull fresh Hackatime numbers on demand. Never called during a render.
  def refresh
    result = Hackatime::Refresher.call(@project)
    # Same trip, because it wants the same thing from the same API and this is
    # the one moment a participant has already accepted a wait. It fills a
    # bounded number of days per run, so the cost here does not grow with how
    # long the program has been running.
    Streaks::Backfill.call(current_user) if result.ok?

    if result.ok?
      redirect_to @project, notice: "Hackatime time refreshed."
    else
      redirect_to @project, alert: "Could not refresh: #{result.error}"
    end
  end

  private

  # No exemption from the onboarding gate, deliberately: the way in is a
  # conversation and builds nothing, so the first project is made here like
  # every one after it and nothing here has to know the flow exists.

  # `exists?` and not `none?`: both `new` and `create` have already built an
  # unsaved project on the association by the time they ask, and that unsaved
  # record counts towards `none?` while it does not exist in the database.
  def first_project? = !current_user.projects.exists?

  # Which of the two answers the gate on a first project got, or nil for
  # somebody who has not answered it yet. Anything else in the parameter is
  # not an answer.
  def idea_answer = params[:idea].presence_in(%w[yes no])

  # The gate is done with when they have said they know what they are building,
  # or when they have said they do not and then read the suggestion. Only ever
  # true on a first project; nobody else is asked.
  def ready_to_start?
    return false unless first_project?

    idea_answer == "yes" || (idea_answer == "no" && params[:ack].present?)
  end

  # Somebody who answered "not yet" gets the suggestion typed in for them
  # rather than described. A prefilled field is an editable one, so this costs
  # nothing to anybody who wanted something else.
  def suggested_title = idea_answer == "no" ? "Personal website" : nil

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
  # than raising when Hackatime is unreachable. The form still works, it just
  # falls back to free text.
  def available_hackatime_projects
    return [] unless current_user.hackatime_connected?

    Hackatime::Client.new(current_user.hackatime_access_token)
                     .projects(start_date: current_user.counting_start_on)
  rescue Hackatime::Client::Error => e
    Rails.logger.warn("Could not list Hackatime projects: #{e.message}")
    []
  end

  # An approved submission is the record of what was approved. Its owner
  # changing it afterwards would leave the reviewer's justification describing
  # something that no longer exists. Admins can still correct one, and that
  # correction lands in the trail.
  def require_owner_editable!
    return if @project.owner_editable?

    redirect_to @project, alert: "This submission has been approved and can no longer be changed."
  end

  def block_when_locked
    return unless submissions_locked?

    redirect_to projects_path, alert: settings.default_locked_message
  end
end
