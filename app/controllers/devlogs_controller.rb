# frozen_string_literal: true

# Hours gating lives on Devlog.gate, not here, so the form and the rule can never disagree.
class DevlogsController < ApplicationController
  before_action :set_project
  before_action :set_devlog, only: %i[edit update destroy]
  before_action :block_while_in_review, only: %i[edit update destroy]
  before_action :block_after_approval, only: %i[edit update destroy]
  before_action :block_when_locked
  before_action :block_when_suspended, only: :create

  def create
    @devlog = @project.devlogs.new(devlog_params)

    if @devlog.save
      @project.devlog_draft&.destroy
      redirect_to @project, notice: "Devlog posted on #{@project.title.truncate(60)}."
    else
      @tour = false
      @devlog_tour = false
      render "projects/show", status: :unprocessable_content
    end
  end

  def edit
  end

  def update
    if @devlog.edit!(devlog_params)
      redirect_to project_path(@project, anchor: "devlog_#{@devlog.id}"), notice: "Devlog on #{@project.title.truncate(60)} was updated."
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    @devlog.destroy!
    redirect_to @project, notice: "Devlog deleted. Its tracked time carries over to your next devlog.", status: :see_other
  end

  private

  # An empty file list must leave the current media alone, since assigning one replaces them all.
  def devlog_params
    permitted = params.require(:devlog).permit(:body, :link, media: [])
    permitted[:media] = Array(permitted[:media]).compact_blank
    permitted.delete(:media) if permitted[:media].empty?
    permitted
  end

  def set_project = @project = current_user.projects.find(params[:project_id])

  def set_devlog = @devlog = @project.devlogs.find(params[:id])

  def block_while_in_review
    return unless @project.submitted?

    redirect_to @project, alert: "Devlogs can't be edited while the project is being reviewed."
  end

  # A reviewed devlog is part of the record the approval was given on.
  def block_after_approval
    return if @devlog.pending?

    redirect_to @project, alert: "Reviewed devlogs can't be edited."
  end

  def block_when_locked
    return unless submissions_locked?

    redirect_to @project, alert: settings.default_locked_message
  end

  def block_when_suspended
    redirect_to @project, alert: SUSPENDED_ALERT if current_user.suspended?
  end
end
