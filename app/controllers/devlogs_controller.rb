# frozen_string_literal: true

# Hours gating lives on Devlog.gate, not here, so the form and the rule can never disagree.
class DevlogsController < ApplicationController
  before_action :set_project
  before_action :set_devlog, only: %i[edit update]
  before_action :block_while_in_review, only: %i[edit update]

  def create
    @devlog = @project.devlogs.new(devlog_params)

    if @devlog.save
      redirect_to @project, notice: "Devlog posted."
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
      redirect_to project_path(@project, anchor: "devlog_#{@devlog.id}"), notice: "Devlog updated."
    else
      render :edit, status: :unprocessable_content
    end
  end

  private

  def devlog_params = params.require(:devlog).permit(:body, :link, :media)

  def set_project = @project = current_user.projects.find(params[:project_id])

  def set_devlog = @devlog = @project.devlogs.find(params[:id])

  def block_while_in_review
    return unless @project.submitted?

    redirect_to @project, alert: "Devlogs can't be edited while the project is being reviewed."
  end
end
