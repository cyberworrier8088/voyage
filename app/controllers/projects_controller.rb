# frozen_string_literal: true

class ProjectsController < ApplicationController
  include HackatimeProjects

  AGED_OUT_MESSAGE = "You're over 18, so you can't start new projects. " \
                     "You can still finish and submit what you've started, and spend your coins."

  before_action :set_project, only: %i[show edit update destroy refresh ship]
  before_action :block_when_locked, only: %i[new create edit update destroy ship]
  # Not on ship/edit/update: aged-out users can still finish what they started.
  before_action :block_when_aged_out, only: %i[new create]
  before_action :require_owner_editable!, only: %i[edit update destroy]

  # Throttled to bound outbound Hackatime calls, which run on this app's own
  # rate-limit ticket with Hackatime.
  throttle to: 6, within: 1.minute, only: :refresh,
           with: -> { redirect_to projects_path, alert: "Easy now. Try again in a moment." }

  def index
    @projects = current_user.projects.newest_first.includes(:hackatime_links, screenshot_attachment: :blob)
  end

  def show
    # `Outcome#key` names the act (not just status), so a reship after
    # approval reads as new news, not the same news again. Marked seen here,
    # on this render, so the celebration only shows once.
    @outcome = Outcome.for(@project)
    @celebrate = @outcome.present? && @project.outcome_seen_key != @outcome.key
    @project.update_column(:outcome_seen_key, @outcome.key) if @celebrate

    @tour = current_user.tour_seen_at.nil? && current_user.projects.count == 1
    @devlog_replay = params[:tour] == "devlog"
    # Built here (not in the partial) so DevlogsController can re-render this
    # page with a rejected devlog in its place, text and errors intact.
    @devlog = @project.devlogs.new
    # Only once the first tour is done, so the two overlays never stack.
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

    # `:the_work` context judges a first project on title/description alone;
    # ship! later uses the default context, which requires a screenshot.
    if @project.save(context: first ? :the_work : nil)
      HackatimeRefreshJob.perform_later(@project.id) if current_user.hackatime_connected?
      # A first project's page shows the walkthrough; see Ui::TourComponent::SHOW_STEPS.
      if first
        redirect_to @project,
                    notice: "Saved. Build it, then ship it here when it's finished."
      else
        redirect_to @project, notice: "Draft saved. Ship it when it's ready."
      end
    else
      @first = first
      # Past the gate by definition; re-asking would throw away the answer.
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

  # Soft delete (same as the admin path), so ledger entries pointing at this
  # submission don't dangle.
  def destroy
    if @project.delete_by!(actor: current_user, reason: "Withdrawn by the owner.")
      redirect_to projects_path, notice: "Submission withdrawn.", status: :see_other
    else
      redirect_to @project, alert: "Approved submissions can't be withdrawn.", status: :see_other
    end
  end

  def ship
    if @project.user.last_name_incomplete?
      return redirect_to @project, alert: "Your Hack Club account needs your full last name " \
                                          "before you can submit. The banner up top explains."
    end
    unless @project.user.can_ship?
      return redirect_to @project, alert: "Your identity isn't verified yet, so you " \
                                          "can't submit. The banner up top has the link."
    end

    if @project.ship!(actor: current_user, tags: ship_params)
      redirect_to @project, notice: "Shipped. A reviewer will take it from here."
    else
      redirect_to @project, alert: "That submission is already with the reviewers."
    end
  rescue ActiveRecord::RecordInvalid => e
    # Most likely the round closing between render and button press.
    redirect_to @project, alert: e.record.errors.full_messages.to_sentence
  end

  def refresh
    result = Hackatime::Refresher.call(@project)
    if result.ok?
      redirect_to @project, notice: "Hackatime time refreshed."
      # Backfill is up to 14 Hackatime calls; run off-request.
      StreaksBackfillJob.perform_later(current_user.id)
    else
      redirect_to @project, alert: "Could not refresh: #{result.error}"
    end
  end

  private

  # `exists?`, not `none?`: `new`/`create` build an unsaved project on the
  # association before calling this, which `none?` would count against them.
  def first_project? = !current_user.projects.exists?

  def idea_answer = params[:idea].presence_in(%w[yes no])

  # Only ever true on a first project.
  def ready_to_start?
    return false unless first_project?

    idea_answer == "yes" || (idea_answer == "no" && params[:ack].present?)
  end

  def suggested_title = idea_answer == "no" ? "Personal website" : nil

  # Optional so a bare POST from a reship keeps the tags already recorded.
  def ship_params
    params.fetch(:project, {}).permit(:project_type, platforms: []).to_h
  end

  # Scoping through current_user is the whole authorization story here.
  def set_project
    @project = current_user.projects.find(params[:id])
  end

  # An approved submission is the record of what was approved; editing it
  # would make the reviewer's justification describe something else. Admins
  # can still correct one via a separate path.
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
