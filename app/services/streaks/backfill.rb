# frozen_string_literal: true

module Streaks
  # `/hours` costs one request per day; never called from a render, since this talks to the network.
  class Backfill
    DEFAULT_LIMIT = 14

    Result = Data.define(:ok, :error, :days_fetched, :streak_days) do
      def ok? = ok
    end

    def self.call(...) = new(...).call

    def initialize(user, limit: DEFAULT_LIMIT)
      @user = user
      @limit = limit
    end

    def call
      return failure("Hackatime is not connected") unless @user.hackatime_connected?

      fetched = fetch_missing_days
      Recount.call(@user)

      Result.new(ok: true, error: nil, days_fetched: fetched,
                 streak_days: @user.reload.streak_days)
    rescue Hackatime::Client::Unauthorized => e
      @user.disconnect_hackatime!
      failure(e.message)
    rescue Hackatime::Client::Error => e
      Recount.call(@user)
      failure(e.message)
    end

    private

    def fetch_missing_days
      known = @user.activity_days.pluck(:on).to_set
      fetched = 0
      yesterday = @user.today - 1
      # Yesterday recorded while it was still today holds only part of the day.
      day_ended_at = Time.find_zone(@user.time_zone_or_default).local(@user.today.year, @user.today.month, @user.today.day)
      known.delete(yesterday) if @user.activity_days.where(on: yesterday).where(updated_at: ...day_ended_at).exists?

      dates_to_check.each do |date|
        next if known.include?(date) && date != @user.today
        break if fetched >= @limit

        seconds = client.total_seconds(start_date: date, end_date: date)
        day = ActivityDay.record!(user: @user, on: date, seconds: seconds, source: :tracked)
        day.touch if date == yesterday && !day.saved_changes?
        record_linked_seconds(day, total: seconds)
        fetched += 1
      end

      fetched
    end

    # Time on projects linked to Voyage, for the admin coding-DAU figure. Linked time can't exceed the
    # day's total, so a short day needs no second request.
    def record_linked_seconds(day, total:)
      return if @user.hackatime_user_id.blank?

      names = linked_project_names
      linked = if total < ActivityDay::CODING_DAY_SECONDS || names.empty?
                 0
               else
                 starts_at = Time.find_zone(@user.time_zone_or_default).local(day.on.year, day.on.month, day.on.day)
                 client.stats_seconds(@user.hackatime_user_id, projects: names,
                                                               start_date: starts_at, end_date: starts_at.end_of_day)
               end
      day.update_column(:linked_seconds, linked) unless linked.nil?
    rescue Hackatime::Client::Unauthorized
      raise
    rescue Hackatime::Client::Error => e
      Rails.logger.info("[streaks] linked seconds for user #{@user.id} on #{day.on} not fetched: #{e.message}")
    end

    def linked_project_names
      @linked_project_names ||= HackatimeLink.joins(:project).where(projects: { user_id: @user.id })
                                             .distinct.pluck(:hackatime_project_name)
    end

    def dates_to_check
      start_on = @user.counting_start_on || @user.created_at.to_date
      today = @user.today
      return [] if start_on > today

      (start_on..today).to_a.reverse
    end

    def client = @client ||= Hackatime::Client.new(@user.hackatime_access_token)

    def failure(message)
      Result.new(ok: false, error: message, days_fetched: 0, streak_days: @user.streak_days)
    end
  end
end
