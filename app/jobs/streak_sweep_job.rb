# frozen_string_literal: true

# Daily pass over everyone with a streak going, sending an at-risk or
# streak-ended nudge as needed.
#
# Not scheduled by anything in this repo yet — invoke via console, host
# cron, or a scheduler. Idempotent over one day so any of those, run
# repeatedly, is safe.
class StreakSweepJob < ApplicationJob
  queue_as :default

  # Late enough that "you have not worked today" is true, early enough that
  # there is an evening left to do something about it.
  NUDGE_FROM_HOUR = 19

  def perform
    User.where("streak_days > 0").find_each do |user|
      sweep(user)
    rescue StandardError => e
      # Reported to the error board, not just logged, so a nightly repeat
      # failure for one user is visible.
      Rails.logger.warn("[streaks] sweep failed for user #{user.id}: #{e.message}")
      ErrorReport.record(source: self.class.name, error: e, subject: user)
    end
  end

  private

  def sweep(user)
    was = user.streak_days
    # Recount first, since it knows about freezes — otherwise this could
    # nudge someone whose gap was already covered.
    now = Streaks::Recount.call(user)

    return Notices.streak_ended(user, was: was) if now.zero?

    Notices.streak_at_risk(user) if at_risk?(user)
  end

  # Hour is read in the user's zone, not the server's. Checks `qualified?`,
  # not row presence — 5 minutes tracked creates a row but doesn't save the
  # streak.
  def at_risk?(user)
    return false if Time.current.in_time_zone(user.time_zone_or_default).hour < NUDGE_FROM_HOUR

    today = user.activity_days.find_by(on: user.today)
    today.blank? || !today.qualified?
  end
end
