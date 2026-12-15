# frozen_string_literal: true

class LapseTimelapsesController < ApplicationController
  def index
    @project = current_user.projects.find(params[:project_id])
    @devlog = @project.devlogs.find_by(id: params[:devlog_id]) if params[:devlog_id].present?
    @selected = Array(params[:selected]).map(&:to_s)
    kinds = params[:kinds].respond_to?(:to_unsafe_h) ? params[:kinds].to_unsafe_h : {}
    @kinds = kinds.select { |_, kind| LapseClassification.kind_names.include?(kind) }
    if current_user.lapse_connected? && @project.hackatime_links.any?
      @result = Lapse::AttachableTimelapses.call(@project, devlog: @devlog)
    end
    @classifications = LapseClassification.where(project: @project, lapse_id: @result.entries.map { |e| e.timelapse.id }).index_by(&:lapse_id) if @result&.ok?
    render layout: false
  end
end
