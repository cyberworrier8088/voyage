# frozen_string_literal: true

# Fills CodingDay for the admin stats: today and yesterday on every run, since both can still grow,
# plus a few older days a member has no row for yet.
class CodingDaysSyncJob < ApplicationJob
  BACKFILL_DAYS_PER_RUN = 7

  queue_as :default
  queue_with_priority 20
  # A Hackatime outage can stretch one run past the hour; a second run would sync the same members again.
  limits_concurrency to: 1, key: "coding-days-sync", duration: 2.hours, on_conflict: :discard

  def perform
    User.in_good_standing.where.not(hackatime_access_token: nil).where.not(hackatime_user_id: [ nil, "" ])
        .where(id: Project.joins(:hackatime_links).select(:user_id)).find_each do |user|
      sync(user)
    rescue StandardError => e
      Rails.logger.warn("[coding-days] sync failed for user #{user.id}: #{e.message}")
      Sentry.capture_exception(e, extra: { user_id: user.id })
    end
  end

  private

  def sync(user)
    names = HackatimeLink.joins(:project).where(projects: { user_id: user.id }).distinct.pluck(:hackatime_project_name)
    client = Hackatime::Client.new(user.hackatime_access_token)

    dates_for(user).each do |date|
      starts_at = Time.find_zone(Stats::TIME_ZONE).local(date.year, date.month, date.day)
      seconds = client.stats_seconds(user.hackatime_user_id, projects: names,
                                                              start_date: starts_at, end_date: starts_at.end_of_day)
      CodingDay.record!(user, on: date, seconds: seconds) unless seconds.nil?
    end
  rescue Hackatime::Client::Unauthorized
    user.disconnect_hackatime!
  rescue Hackatime::Client::Error => e
    Rails.logger.info("[coding-days] #{user.id} not synced: #{e.message}")
  end

  def dates_for(user)
    today = Time.current.in_time_zone(Stats::TIME_ZONE).to_date
    first = [ user.counting_start_on || user.created_at.in_time_zone(Stats::TIME_ZONE).to_date, today - 1 ].min
    known = user.coding_days.where(on: first..today).pluck(:on).to_set
    missing = (first...(today - 1)).reject { |date| known.include?(date) }.last(BACKFILL_DAYS_PER_RUN)

    [ today, today - 1, *missing.reverse ]
  end
end
