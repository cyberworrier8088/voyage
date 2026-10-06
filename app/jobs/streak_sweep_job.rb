# frozen_string_literal: true

class StreakSweepJob < ApplicationJob
  queue_as :default

  NUDGE_FROM_HOUR = 19

  def perform
    User.where("streak_days > 0").find_each do |user|
      sweep(user)
    rescue StandardError => e
      Rails.logger.warn("[streaks] sweep failed for user #{user.id}: #{e.message}")
      Sentry.capture_exception(e, extra: { user_id: user.id })
    end
  end

  private

  def sweep(user)
    was = user.streak_days
    # Recount first, since it knows about freezes: otherwise this could nudge someone whose gap was already covered.
    now = Streaks::Recount.call(user)

    if now.zero?
      Notification.record!(
        user: user, kind: :streak, title: "Your #{was}-day streak ended",
        body: "You keep everything you earned during it.",
        path: Notification.routes.overview_path
      )
      return Notices.streak_ended(user, was: was)
    end

    return unless at_risk?(user) && !nudged_today?(user)

    Notification.record!(
      user: user, kind: :streak, title: "Your #{user.streak_days}-day streak is at risk",
      body: "No tracked time yet today. Any tracked work keeps it going.",
      path: Notification.routes.overview_path, payload: { "at_risk_on" => user.today.iso8601 }
    )
    Notices.streak_at_risk(user)
  end

  # The job runs hourly, so every evening hour would otherwise nudge again.
  def nudged_today?(user)
    Notification.streak.where(user: user).exists?([ "payload->>'at_risk_on' = ?", user.today.iso8601 ])
  end

  # Checks `qualified?`, not row presence: 5 minutes tracked creates a row but doesn't save the streak.
  def at_risk?(user)
    return false if Time.current.in_time_zone(user.time_zone_or_default).hour < NUDGE_FROM_HOUR

    today = user.activity_days.find_by(on: user.today)
    today.blank? || !today.qualified?
  end
end
