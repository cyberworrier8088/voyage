# frozen_string_literal: true

module Streaks
  # Streak is stored, not computed on render, because computing it can write
  # (a missed day may spend a freeze). Runs from acts / the Hackatime refresh.
  # Idempotent: running it repeatedly yields the same streak/freezes/spends.
  class Recount
    # A stockpile is a streak that cannot break.
    MAX_FREEZES = 2

    def self.call(user) = new(user).call

    def initialize(user)
      @user = user
      @threshold = Setting.current.streak_threshold_seconds
      @start_on = user.counting_start_on
      @today = user.today
    end

    def call
      # Locked: without it, two concurrent recounts (nightly sweep + a
      # refresh) could both compute against the same days and the last write
      # wins, permanently losing a higher `longest_streak_days` peak.
      @user.with_lock do
        # `reload`: the caller usually just wrote a new day; a cached
        # association would miss it.
        days = @user.activity_days.reload.to_a
        by_date = days.index_by(&:on)
        qualified = days.select { |day| day.qualified?(@threshold) }.map(&:on).to_set

        available = freezes_available(days)
        current, available = walk(by_date, qualified, available)

        @user.update_columns(
          streak_days: current,
          longest_streak_days: [ @user.longest_streak_days, current ].max,
          streak_freezes: available,
          streak_computed_at: Time.current
        )

        Badges.refresh!(@user)

        current
      end
    end

    private

    # One freeze per calendar week with real work, minus what's spent.
    # Derived, not incremented, so running twice can't double-pay.
    def freezes_available(days)
      earned = days.reject(&:day_frozen?).map { |day| day.on.strftime("%G-%V") }.uniq.size
      spent = days.count(&:day_frozen?)

      (earned - spent).clamp(0, MAX_FREEZES)
    end

    # Walks backwards from today (today itself may still be unqualified — not
    # yet broken). A gap is held, not spent, until a qualified day is found
    # beyond it; otherwise walking off the end of a first week would spend
    # freezes on days before the user even signed up.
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
          # Already covered by a freeze spent on an earlier run.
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

    # Nothing before the day their time started counting.
    def in_window?(date) = @start_on.blank? || date >= @start_on
  end
end
