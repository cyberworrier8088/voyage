# frozen_string_literal: true

class DevlogDraftPreviewsController < ApplicationController
  def show
    @project = current_user.projects.find(params[:project_id])
    @draft = @project.devlog_draft
    if @draft
      # Never saved or validated: Devlog's create callbacks lock the project and stamp its hours.
      @devlog = Devlog.new(body: @draft.body, link: (@draft.link if @draft.link.to_s.match?(HttpUrl::FORMAT)),
                           covered_seconds: Devlog.payout(@project).covered_seconds)
      @mentioned = Mentions.users_in(@devlog.body).and(User.publicly_visible).where.not(id: current_user.id)
      @media = @draft.media.attachments.select(&:persisted?) + timelapses
    end
    render layout: false
  end

  private

  def timelapses
    return [] if @draft.lapse_ids.empty?

    result = Lapse::AttachableTimelapses.call(@project) if current_user.lapse_connected?
    unless result&.ok?
      @lapse_failed = true
      return []
    end

    result.selectable.index_by(&:id).values_at(*@draft.lapse_ids).compact
          .map { |timelapse| DevlogTimelapse.new(DevlogTimelapse.attributes_from(timelapse)) }
          .sort_by(&:recorded_at)
  end
end
