# frozen_string_literal: true

# The daily walk past everybody with a run going, in their own evening.
#
# Two messages come out of it: the run is about to end, and the run has ended.
# Both are the bot's job because both are about something that happens when
# nobody is looking at the site. Every other notification in the program
# follows an act.
#
# Nothing schedules this yet. There is no recurring adapter configured in this
# repo, so it runs when something runs it: `SweepStreaks.perform_later` from a
# console, a host cron calling `bin/rails runner`, or a scheduler added later.
# Written as one idempotent pass over one day so any of those is safe, and safe
# to run twice.
class StreakSweepJob < ApplicationJob
  queue_as :default

  # Where in somebody's own day the nudge lands. Late enough that "you have not
  # worked today" is true rather than premature, early enough that there is
  # still an evening left to do something about it.
  NUDGE_FROM_HOUR = 19

  def perform
    User.where("streak_days > 0").find_each do |user|
      sweep(user)
    rescue StandardError => e
      # One participant's bad row must not end the pass for everybody else.
      Rails.logger.warn("[streaks] sweep failed for user #{user.id}: #{e.message}")
    end
  end

  private

  def sweep(user)
    was = user.streak_days
    # Recount first. It is the thing that knows about freezes, and a nudge sent
    # to somebody whose gap was already covered is a nudge about nothing.
    now = Streaks::Recount.call(user)

    return Notices.streak_ended(user, was: was) if now.zero?

    Notices.streak_at_risk(user) if at_risk?(user)
  end

  # Their today is far enough along to say something, and nothing on it has
  # crossed the threshold yet. The hour is read in their zone and not the
  # server's: the whole point of holding a timezone is that a streak boundary
  # is local.
  #
  # `qualified?` rather than "a row exists": five minutes of tracked time makes
  # a row and does not save a run, so a nudge suppressed by that row is a nudge
  # somebody needed.
  def at_risk?(user)
    return false if Time.current.in_time_zone(user.time_zone_or_default).hour < NUDGE_FROM_HOUR

    today = user.activity_days.find_by(on: user.today)
    today.blank? || !today.qualified?
  end
end
