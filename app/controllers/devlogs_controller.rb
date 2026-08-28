# frozen_string_literal: true

# Posting a devlog. No edit action — see the route for why.
#
# Hours gating lives on Devlog.gate, not here, so the form and the rule can never disagree.
class DevlogsController < ApplicationController
  before_action :set_project

  def create
    @devlog = @project.devlogs.new(devlog_params)

    if @devlog.save
      redirect_to @project, notice: "Devlog posted. It's reviewed with the submission."
    else
      # Re-render with the text still in the box — a devlog can be 2000 chars,
      # too much to lose to a redirect + flash.
      @tour = false
      @devlog_tour = false
      render "projects/show", status: :unprocessable_content
    end
  end

  private

  def devlog_params = params.require(:devlog).permit(:body, :link, :media)

  def set_project = @project = current_user.projects.find(params[:project_id])
end
