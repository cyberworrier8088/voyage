# frozen_string_literal: true

class LapseTimelapsesController < ApplicationController
  def index
    @project = current_user.projects.find(params[:project_id])
    @devlog = @project.devlogs.find_by(id: params[:devlog_id]) if params[:devlog_id].present?
    @selected = Array(params[:selected]).map(&:to_s)
    if current_user.lapse_connected? && @project.hackatime_links.any?
      @result = Lapse::AttachableTimelapses.call(@project, devlog: @devlog)
    end
    render layout: false
  end
end
