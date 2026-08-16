# frozen_string_literal: true

# The list of Hackatime project names somebody can tick, for the submission
# form and for the frame that swaps in after the handshake.
module HackatimeProjects
  extend ActiveSupport::Concern

  private

  # An empty list rather than an error when Hackatime is having a bad day: it
  # reads as "nothing logged yet", which is the truth often enough, and the
  # form still works because the field falls back to free text.
  def available_hackatime_projects
    return [] unless current_user.hackatime_connected?

    Hackatime::Client.new(current_user.hackatime_access_token)
                     .projects(start_date: current_user.counting_start_on)
  rescue Hackatime::Client::Error => e
    Rails.logger.warn("Could not list Hackatime projects: #{e.message}")
    []
  end
end
