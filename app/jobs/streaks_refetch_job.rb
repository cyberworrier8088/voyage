# frozen_string_literal: true

# Recorded days are cut at midnight in the zone the member had then, so a zone change leaves time on the wrong day.
class StreaksRefetchJob < ApplicationJob
  DAYS = 7

  queue_as :default

  retry_on Hackatime::Client::Error, attempts: 4, wait: :polynomially_longer
  discard_on ActiveRecord::RecordNotFound

  def perform(user_id)
    user = User.find(user_id)
    return unless user.hackatime_connected? && user.hackatime_user_id.present?
    # Refetch zeroes the days of a member with no linked projects.
    return if Streaks::Backfill.project_names(user).empty?
    return if Streaks::Refetch.call(user, days: DAYS, keep_qualified: true)

    raise Hackatime::Client::Error, "streak refetch failed for user #{user.id}" if user.hackatime_connected?
  end
end
