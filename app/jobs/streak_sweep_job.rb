# frozen_string_literal: true

# The daily walk past everybody with a run going, in their own evening. The two
# messages it sends are the only ones in the program that follow a non-event
# rather than an act.
#
# Nothing schedules this yet: there is no recurring adapter in this repo, so it
# runs when something runs it. Written as one idempotent pass over one day, so
# a console call, a host cron or a scheduler are all safe, and safe twice.
class StreakSweepJob < ApplicationJob
  queue_as :default

  # Late enough that "you have not worked today" is true, early enough that
  # there is an evening left to do something about it.
  NUDGE_FROM_HOUR = 19

  def perform
    User.where("streak_days > 0").find_each do |user|
      sweep(user)
    rescue StandardError => e
      # On the error board rather than only in the log: a failure that repeats
      # nightly for one user should be visible to whoever reads the board.
      Rails.logger.warn("[streaks] sweep failed for user #{user.id}: #{e.message}")
      ErrorReport.record(source: self.class.name, error: e, subject: user)
    end
  end

  private

  def sweep(user)
    was = user.streak_days
    # Recount first: it knows about freezes, and a nudge to somebody whose gap
    # was already covered is a nudge about nothing.
    now = Streaks::Recount.call(user)

    return Notices.streak_ended(user, was: was) if now.zero?

    Notices.streak_at_risk(user) if at_risk?(user)
  end

  # The hour is read in their zone, not the server's. `qualified?` rather than
  # "a row exists": five minutes of tracked time makes a row and does not save
  # a run, so a nudge suppressed by that row is one somebody needed.
  def at_risk?(user)
    return false if Time.current.in_time_zone(user.time_zone_or_default).hour < NUDGE_FROM_HOUR

    today = user.activity_days.find_by(on: user.today)
    today.blank? || !today.qualified?
  end
end
