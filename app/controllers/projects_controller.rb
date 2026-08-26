# frozen_string_literal: true

class ProjectsController < ApplicationController
  include HackatimeProjects

  AGED_OUT_MESSAGE = "You're over 18, so you can't start new projects. " \
                     "You can still finish and submit what you've started, and spend your coins."

  before_action :set_project, only: %i[show edit update destroy refresh ship]
  before_action :block_when_locked, only: %i[new create edit update destroy ship]
  # Not on `ship`, `edit` or `update`: what they already have is still theirs to
  # finish.
  before_action :block_when_aged_out, only: %i[new create]
  before_action :require_owner_editable!, only: %i[edit update destroy]

  # The one action that waits on Hackatime on purpose, so a click can say what
  # happened. Bounded to a few per minute: an unthrottled fan-out here is
  # sustained outbound traffic against Hackatime, on the app's own ticket.
  throttle to: 6, within: 1.minute, only: :refresh,
           with: -> { redirect_to projects_path, alert: "Easy now. Try again in a moment." }

  def index
    @projects = current_user.projects.newest_first.includes(:hackatime_links, screenshot_attachment: :blob)
  end

  # The middle leg of the walkthrough is for the project somebody has just
  # made, so the count is one rather than none: by now it is saved.
  def show
    # The news, and whether this is the render that breaks it. `Outcome#key`
    # names the act rather than the status, so a reship after an approval is a
    # second piece of news and not the same one again. Recorded here, on the
    # way out, because the celebration is worth one visit: a maker who opens
    # the page a week later wants the verdict and the next act, not the coins
    # counting up a fourth time.
    @outcome = Outcome.for(@project)
    @celebrate = @outcome.present? && @project.outcome_seen_key != @outcome.key
    @project.update_column(:outcome_seen_key, @outcome.key) if @celebrate

    @tour = current_user.tour_seen_at.nil? && current_user.projects.count == 1
    # Settings asking for the devlog walk again, on whichever submission the
    # link was built for.
    @devlog_replay = params[:tour] == "devlog"
    # The empty form the devlog panel renders. Built here rather than in the
    # partial so DevlogsController can render this page back with a rejected
    # one in its place, text and errors intact.
    @devlog = @project.devlogs.new
    # The second walk, and only once the first is behind them: two overlays on
    # one page is nobody's idea of a welcome.
    @devlog_tour = @devlog_replay ||
                   (current_user.tour_seen_at.present? && current_user.devlog_tour_seen_at.nil?)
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
    first = first_project?

    # `:the_work` judges a first project on the title and description alone.
    # `ship!` saves in the default context, so nothing reaches a reviewer
    # without a screenshot.
    if @project.save(context: first ? :the_work : nil)
      # Off the request: a save should not wait on Hackatime to say "Saved."
      HackatimeRefreshJob.perform_later(@project.id) if current_user.hackatime_connected?
      # A first one lands on the project page with the middle leg of the
      # walkthrough waiting on it; see `Ui::TourComponent::SHOW_STEPS`.
      if first
        redirect_to @project,
                    notice: "Saved. Build it, then ship it here when it's finished."
      else
        redirect_to @project, notice: "Draft saved. Ship it when it's ready."
      end
    else
      @first = first
      # Past the gate by definition: asking again would throw the answer away.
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
      HackatimeRefreshJob.perform_later(@project.id) if current_user.hackatime_connected?
      redirect_to @project, notice: "Submission updated."
    else
      @available_hackatime_projects = available_hackatime_projects
      render :edit, status: :unprocessable_content
    end
  end

  # A withdrawal is the owner's take-down, not an erasure: the same soft
  # delete the admin path uses, so the ledger entries that point at this
  # submission keep a record to point at. `destroy!` here once deleted the
  # row outright and left them dangling.
  def destroy
    if @project.delete_by!(actor: current_user, reason: "Withdrawn by the owner.")
      redirect_to projects_path, notice: "Submission withdrawn.", status: :see_other
    else
      redirect_to @project, alert: "Approved submissions can't be withdrawn.", status: :see_other
    end
  end

  def ship
    if @project.ship!(actor: current_user)
      redirect_to @project, notice: "Shipped. A reviewer will take it from here."
    else
      redirect_to @project, alert: "That submission is already with the reviewers."
    end
  rescue ActiveRecord::RecordInvalid => e
    # Most likely the round closing between the render and the button press.
    redirect_to @project, alert: e.record.errors.full_messages.to_sentence
  end

  # Never called during a render.
  def refresh
    result = Hackatime::Refresher.call(@project)
    if result.ok?
      redirect_to @project, notice: "Hackatime time refreshed."
      # The day-by-day backfill is up to fourteen more Hackatime calls, and
      # nobody is watching it happen: off the request, where it belongs. The
      # recount it ends with fixes the streak columns either way.
      StreaksBackfillJob.perform_later(current_user.id)
    else
      redirect_to @project, alert: "Could not refresh: #{result.error}"
    end
  end

  private

  # `exists?` and not `none?`: both `new` and `create` have already built an
  # unsaved project on the association by the time they ask, and that unsaved
  # record counts towards `none?` while it does not exist in the database.
  def first_project? = !current_user.projects.exists?

  def idea_answer = params[:idea].presence_in(%w[yes no])

  # Past the gate: they know what they are building, or they have read the
  # suggestion. Only ever true on a first project.
  def ready_to_start?
    return false unless first_project?

    idea_answer == "yes" || (idea_answer == "no" && params[:ack].present?)
  end

  # Typed in rather than described. The field is still editable.
  def suggested_title = idea_answer == "no" ? "Personal website" : nil

  # Scoping through `current_user` is the whole authorization story: somebody
  # else's project is simply not found.
  def set_project
    @project = current_user.projects.find(params[:id])
  end

  # An approved submission is the record of what was approved: editing it
  # would leave the reviewer's justification describing something else. Admins
  # can still correct one, and that lands in the trail.
  def require_owner_editable!
    return if @project.owner_editable?

    redirect_to @project, alert: "Approved submissions can't be changed."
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
