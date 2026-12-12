# frozen_string_literal: true

module Stats
  # Headline activity: signups, daily/weekly/monthly active users and the daily series behind them.
  class Overview
    Figure = Data.define(:value, :previous) do
      def change = previous.to_i.zero? ? nil : (value - previous).to_f / previous
    end

    # Named apart from the old :overview key, whose cached hashes have no :coders.
    def self.call(filter) = Stats.fetch(:activity_overview, filter) { new(filter).to_h }

    def initialize(filter)
      @filter = filter
      @today = filter.today
    end

    def to_h
      {
        signups: Figure.new(users.where(created_at: filter.window).count,
                            users.where(created_at: filter.previous_window).count),
        dau: Figure.new(active_between(today, today), active_between(today - 1, today - 1)),
        coders: Figure.new(coding.where(on: today).count, coding.where(on: today - 1).count),
        wau: Figure.new(active_between(today - 6, today), active_between(today - 13, today - 7)),
        mau: Figure.new(active_between(today - 29, today), active_between(today - 59, today - 30)),
        stickiness: stickiness,
        shippers: Figure.new(shippers_in(filter.window), shippers_in(filter.previous_window)),
        daily: daily
      }
    end

    private

    attr_reader :filter, :today

    def users = filter.users

    def visits = VisitDay.where(user_id: users.select(:id))

    def active_between(from, to) = visits.where(on: from..to).distinct.count(:user_id)

    def coding = CodingDay.coded.where(user_id: users.select(:id))

    # Average daily actives over the last 30 days, divided by monthly actives.
    def stickiness
      mau = active_between(today - 29, today)
      daily_total = visits.where(on: (today - 29)..today).count
      Stats.ratio(daily_total / 30.0, mau)
    end

    def shippers_in(window)
      ShipSnapshot.joins(:project).where(created_at: window, projects: { user_id: users.select(:id) })
                  .distinct.count("projects.user_id")
    end

    def daily
      active = visits.where(on: filter.starts_on..today).group(:on).count
      coders = coding.where(on: filter.starts_on..today).group(:on).count
      signups = users.where(created_at: filter.window)
                     .group(Arel.sql("(users.created_at AT TIME ZONE 'UTC' AT TIME ZONE '#{TIME_ZONE}')::date")).count
      (filter.starts_on..today).map do |day|
        { on: day, active: active.fetch(day, 0), coders: coders.fetch(day, 0), signups: signups.fetch(day, 0) }
      end
    end
  end
end
