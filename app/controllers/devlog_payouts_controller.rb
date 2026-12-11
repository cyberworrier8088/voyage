# frozen_string_literal: true

# The project page renders the payout from cached Hackatime totals; this frame refreshes them so the
# devlog form doesn't show "Covers 0m" for time tracked since the last refresh.
class DevlogPayoutsController < ApplicationController
  REFRESH_INTERVAL = 2.minutes

  def show
    @project = current_user.projects.find(params[:project_id])
    @refreshed = refresh
  end

  private

  def refresh
    return false if impersonating?
    return false unless current_user.hackatime_connected? && @project.hackatime_links.any?
    return false unless Rails.cache.write("devlog-payout-refresh:#{@project.id}", true,
                                          expires_in: REFRESH_INTERVAL, unless_exist: true)

    Hackatime::Refresher.call(@project).ok?
  end
end
