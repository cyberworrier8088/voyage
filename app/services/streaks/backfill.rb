# frozen_string_literal: true

module Streaks
  # Fills a participant's activity days from Hackatime, then recounts.
  #
  # `/hours` answers one window at a time, so a day costs a request. A past day
  # never changes, so a day with a reading is never fetched again and only the
  # first run is expensive. That run is capped and walks backwards from today,
  # so the days deciding the current streak land first and the history fills in
  # over the next few refreshes.
  #
  # Never called from a render. This talks to the network.
  class Backfill
    # Enough that an ordinary refresh finishes the job, small enough that a
    # first connect does not sit on the API.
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
      # A partial history beats none, and the next run picks up where this
      # one stopped.
      Recount.call(@user)
      failure(e.message)
    end

    private

    def fetch_missing_days
      known = @user.activity_days.pluck(:on).to_set
      fetched = 0

      dates_to_check.each do |date|
        # The only day still moving, so it is refetched every time.
        next if known.include?(date) && date != @user.today
        break if fetched >= @limit

        seconds = client.total_seconds(start_date: date, end_date: date)
        # Recorded even at zero, so a quiet day is asked about once.
        ActivityDay.record!(user: @user, on: date, seconds: seconds, source: :tracked)
        fetched += 1
      end

      fetched
    end

    # Never before the day their time started counting.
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
