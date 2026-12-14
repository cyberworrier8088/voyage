# frozen_string_literal: true

module Streaks
  class Recount
    MAX_FREEZES = 2

    def self.call(user, refresh_badges: true) = new(user, refresh_badges:).call

    def initialize(user, refresh_badges: true)
      @user = user
      @refresh_badges = refresh_badges
      @threshold = Setting.current.streak_threshold_seconds
      @start_on = user.counting_start_on
      @today = user.today
    end

    def call
      # Locked: without it, two concurrent recounts could lose a higher `longest_streak_days` peak.
      @user.with_lock do
        days = @user.activity_days.reload.to_a
        by_date = days.index_by(&:on)
        qualified = days.select { worked?(it) }.map(&:on).to_set

        available = freezes_available(days, by_date)
        current, available = walk(by_date, qualified, available)

        @user.update_columns(
          streak_days: current,
          longest_streak_days: [ @user.longest_streak_days, current ].max,
          streak_freezes: available,
          streak_computed_at: Time.current
        )

        Badges.refresh!(@user) if @refresh_badges

        current
      end
    end

    private

    # Derived, not incremented, so running twice can't double-pay.
    def freezes_available(days, by_date)
      earned = days.select { worked?(it) }.map { |day| day.on.strftime("%G-%V") }.uniq.size
      spent = days.count { it.day_frozen? && !worked?(it) && follows_worked_day?(it, by_date) }

      (earned - spent).clamp(0, MAX_FREEZES)
    end

    # Site activity once counted as a streak day, so some frozen rows have no worked day behind them.
    # `act` rows are stepped over because `record!` never turns one into a frozen row.
    def follows_worked_day?(day, by_date)
      date = day.on - 1
      date -= 1 while by_date[date] && !worked?(by_date[date]) && !by_date[date].day_tracked?

      by_date[date].present? && worked?(by_date[date])
    end

    # A frozen day can hold some seconds, so a lower threshold later turns it back into a worked day.
    def worked?(day) = day.seconds >= @threshold

    # A gap is held, not spent, until qualified, or a first week would spend freezes before signup.
    def walk(by_date, qualified, available)
      date = @today
      date -= 1 unless qualified.include?(date)
      count = 0
      gaps = []

      while in_window?(date)
        if qualified.include?(date)
          count += 1 + gaps.size
          available -= spend(gaps)
          gaps = []
        elsif by_date[date]&.day_frozen?
          gaps << [ date, true ]
        elsif gaps.count { |_, already| !already } < available
          gaps << [ date, false ]
        else
          break
        end

        date -= 1
      end

      [ count, available ]
    end

    def spend(gaps)
      gaps.count do |date, already_frozen|
        next false if already_frozen

        ActivityDay.record!(user: @user, on: date, source: :frozen)
        true
      end
    end

    def in_window?(date) = @start_on.blank? || date >= @start_on
  end
end
