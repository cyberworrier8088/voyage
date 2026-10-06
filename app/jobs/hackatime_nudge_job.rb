# frozen_string_literal: true

class HackatimeNudgeJob < ApplicationJob
  queue_as :default

  AFTER = 2.days
  # Accounts older than this when the job first runs are left alone rather than all messaged at once.
  UNTIL = 9.days
  SEND_AT_HOUR = 17

  def perform
    candidates.find_each do |user|
      nudge(user)
    rescue StandardError => e
      Rails.logger.warn("[hackatime nudge] failed for user #{user.id}: #{e.message}")
      Sentry.capture_exception(e, extra: { user_id: user.id })
    end
  end

  private

  def candidates
    User.where(hackatime_access_token: nil, hackatime_nudged_at: nil)
        .where(created_at: UNTIL.ago..AFTER.ago)
  end

  def nudge(user)
    return unless Time.current.in_time_zone(user.time_zone_or_default).hour == SEND_AT_HOUR

    user.update_column(:hackatime_nudged_at, Time.current)
    Notices.hackatime_nudge(user)
  end
end
