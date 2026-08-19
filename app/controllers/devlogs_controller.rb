# frozen_string_literal: true

# Posting a devlog. Nothing else: see the route for why there is no edit.
#
# The gate lives on the record (Devlog.gate), so this controller does not check
# the hours itself. It hands the record what was typed and shows whatever the
# record says, which means the form and the rule can never disagree.
class DevlogsController < ApplicationController
  before_action :set_project

  def create
    @devlog = @project.devlogs.new(devlog_params)

    if @devlog.save
      redirect_to @project, notice: "Devlog posted. A reviewer reads it with the submission."
    else
      # Back onto the submission's own page with the text still in the box: a
      # devlog can be two thousand characters, and losing that to a flash
      # message is losing the work.
      @tour = false
      @devlog_tour = false
      render "projects/show", status: :unprocessable_content
    end
  end

  private

  def devlog_params = params.require(:devlog).permit(:body, :link, :media)

  # Scoping through `current_user` is the whole authorization story, the same as
  # everywhere else a participant touches their own submission.
  def set_project = @project = current_user.projects.find(params[:project_id])
end
