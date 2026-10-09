# frozen_string_literal: true

class ProjectsController < ApplicationController
  include HackatimeProjects

  AGED_OUT_MESSAGE = "You're over 18, so you can't start new projects. " \
                     "You can still finish and ship what you've started, and spend your coins."

  # The project page is public: the owner gets their own view, everyone else the public one.
  skip_before_action :require_authentication!, only: :show
  before_action :set_project, only: %i[edit update destroy refresh ship]
  before_action :block_when_locked, only: %i[new create edit update destroy ship]
  before_action :block_when_aged_out, only: %i[new create]
  before_action :require_owner_editable!, only: %i[update destroy]

  throttle to: 6, within: 1.minute, only: :refresh,
           with: -> { redirect_to projects_path, alert: "Try again in a moment." }

  def index
    @projects = paginate(current_user.projects.real.newest_first.includes(:hackatime_links, screenshot_attachment: AttachedMedia::DISPLAY_PRELOAD),
                         per: 24)
    @tutorial_project = current_user.tutorial_project
  end

  def show
    @project = Project.find_by(id: params[:id])
    @preview = own_page? && params[:view] == "public"
    return show_public if @preview || !own_page?

    @outcome = Outcome.for(@project)
    @celebrate = @outcome.present? && @project.outcome_seen_key != @outcome.key
    @project.update_column(:outcome_seen_key, @outcome.key) if @celebrate

    if current_user.tour_seen_at.nil? && current_user.projects.real.count <= 1
      @tour_steps = Ui::TourComponent.show_steps(@project, current_user)
    end
    @devlog_replay = params[:tour] == "devlog"
    @devlog = @project.devlogs.new
    @devlog_tour = @devlog_replay ||
                   (current_user.tour_seen_at.present? && current_user.devlog_tour_seen_at.nil?)
    return unless @project.submitted?

    @queue_position = @project.review_queue_position
    @review_wait_hours = Rails.cache.fetch("review-turnaround", expires_in: Stats::CACHE_TTL) do
      Stats::Engagement.review_turnaround[:median_hours]
    end
  end

  def new
    @tutorial = tutorial_project?
    return redirect_to current_user.tutorial_project if current_user.tutorial_project&.draft?

    @project = current_user.projects.new(@tutorial ? TUTORIAL_FIELDS : { title: suggested_title })
    @project.hackatime_links.build
    @first = !@tutorial && first_project?
    @idea = idea_answer
    @ready = @tutorial || ready_to_start?
    @gate = @first && !@ready
    @available_hackatime_projects = available_hackatime_projects
  end

  def create
    tutorial = tutorial_project?
    first = !tutorial && first_project?
    @project = current_user.projects.new(project_params)
    if tutorial
      @project.tutorial = true
      @project.attach_tutorial_screenshot
    end

    if @project.save(context: first || tutorial ? :the_work : nil)
      HackatimeRefreshJob.perform_later(@project.id) if current_user.hackatime_connected?
      if tutorial
        redirect_to @project, notice: "Saved. Press Ship to finish the tutorial."
      elsif first
        redirect_to @project,
                    notice: "Saved. Ship your project here when it's finished!"
      else
        redirect_to @project, notice: "Draft saved. Ship it when it's ready."
      end
    else
      @tutorial = tutorial
      @first = first
      @idea = idea_answer || "yes"
      @ready = first || tutorial
      @gate = false
      @available_hackatime_projects = available_hackatime_projects
      render :new, status: :unprocessable_content
    end
  end

  def edit
    @locked = !@project.owner_editable?
    @available_hackatime_projects = available_hackatime_projects
  end

  def update
    if @project.update(project_params)
      HackatimeRefreshJob.perform_later(@project.id) if current_user.hackatime_connected?
      redirect_to @project, notice: "Project updated."
    else
      @available_hackatime_projects = available_hackatime_projects
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    if @project.delete_by!(actor: current_user, reason: "Deleted by the owner.")
      redirect_to projects_path, notice: "Project deleted.", status: :see_other
    else
      redirect_to @project, alert: "Approved projects can't be deleted.", status: :see_other
    end
  end

  def ship
    return ship_tutorial if @project.tutorial?

    if @project.user.last_name_incomplete?
      return ship_failed("Your Hack Club account needs your full last name before you can ship. " \
                         "See the banner at the top of the page.")
    end
    unless @project.user.can_ship?
      return ship_failed("Your identity needs to be verified before you can ship. " \
                         "See the banner at the top of the page.")
    end

    summary = params.dig(:project, :reship_summary).to_s.strip
    if @project.shipped_before? && summary.blank?
      return ship_failed("Write what's new since your last ship before reshipping.")
    end

    run = @project.check_runs.newest_first.first
    problem = check_problem(run)
    return ship_failed(problem) if problem

    if @project.ship!(actor: current_user, tags: ship_params, summary: summary, check_run: run,
                      acknowledged_checks: acknowledged_checks & run.warnings.map(&:key))
      redirect_to @project, notice: "Shipped! It's now in the review queue."
    else
      redirect_to @project, alert: "That project is already in the review queue!"
    end
  rescue ActiveRecord::RecordInvalid => e
    ship_failed(e.record.errors.full_messages.to_sentence)
  end

  def refresh
    result = Hackatime::Refresher.call(@project)
    if result.ok?
      redirect_to @project, notice: "Hackatime time refreshed."
      StreaksBackfillJob.perform_later(current_user.id)
    else
      redirect_to @project, alert: "Could not refresh: #{result.error}"
    end
  end

  private

  TUTORIAL_FIELDS = { title: "Practice project",
                      description: "A practice project for the tutorial. It's never reviewed." }.freeze

  def ship_tutorial
    if @project.ship!(actor: current_user)
      redirect_to @project, notice: "You shipped your practice project, nice work! You earned " \
                                    "#{ShopItem::TUTORIAL_PRICE} coins, which is exactly what the tutorial " \
                                    "stickers cost in the shop."
    else
      redirect_to @project, alert: "The tutorial is already finished."
    end
  end

  # The practice project is made once, before the first real one.
  def tutorial_project? = current_user.needs_tutorial_project?

  def first_project? = !current_user.projects.real.exists?

  def idea_answer = params[:idea].presence_in(%w[yes no])

  def ready_to_start?
    return false unless first_project? && !tutorial_project?

    idea_answer == "yes" || (idea_answer == "no" && params[:ack].present?)
  end

  def suggested_title = idea_answer == "no" ? "Personal website" : nil

  def ship_params
    params.fetch(:project, {}).permit(:submitted_elsewhere, :elsewhere_programs,
                                      platforms: [], tutorial_links: []).to_h
  end

  def acknowledged_checks = Array(params.dig(:project, :acknowledged_checks)).map(&:to_s)

  # A Turbo submission keeps the dialog open with what was typed; the checks frame is
  # re-rendered too, since most failures are about a run that went stale.
  def ship_failed(message)
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: [
          turbo_stream.update("ship-error", helpers.dialog_error(message)),
          turbo_stream.replace("project_checks", partial: "project_checks/frame",
                               locals: { project: @project, run: ProjectCheckRun.reusable_for(@project) })
        ], status: :unprocessable_content
      end
      format.html { redirect_to @project, alert: message }
    end
  end

  def check_problem(run)
    if run.nil? || !run.usable_for?(@project)
      "The automated checks haven't finished for your current links. Wait for them, then press Ship again."
    elsif run.blocking_failures.any?
      "Fix these before shipping: #{run.blocking_failures.map(&:label).to_sentence}."
    elsif run.unacknowledged(acknowledged_checks).any?
      "Tick the warnings you're shipping past: #{run.unacknowledged(acknowledged_checks).map(&:label).to_sentence}."
    end
  end

  # Scoping through current_user is the whole authorization story here.
  def set_project
    @project = current_user.projects.find(params[:id])
  end

  def own_page? = signed_in? && current_user.onboarded? && @project&.user == current_user

  # 404 rather than 403 for a hidden owner's project: whether it exists is not the requester's business.
  def show_public
    raise ActionController::RoutingError, "Not Found" unless @project&.publicly_viewable?

    @devlogs = @project.devlogs.unscope(:order).newest_first.includes(media_attachment: AttachedMedia::DISPLAY_PRELOAD).to_a
    @activity = DevlogActivity.for(@devlogs, viewer: current_user)
    render :public
  end

  def require_owner_editable!
    return if @project.owner_editable?

    redirect_to @project, alert: "A project can't be edited while it's being reviewed. " \
                                 "Please contact a site admin if you need to do so."
  end

  def block_when_locked
    return unless submissions_locked?

    redirect_to projects_path, alert: settings.default_locked_message
  end

  def block_when_aged_out
    return if current_user.can_start_projects?

    redirect_to projects_path, alert: AGED_OUT_MESSAGE
  end
end
