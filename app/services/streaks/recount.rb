# frozen_string_literal: true

module Streaks
  # The one number in the progression layer that is stored rather than summed
  # on the spot, because computing it *writes*: a missed day may spend a
  # freeze, and a spend is a fact to record rather than recalculate. So this
  # runs from acts and from the Hackatime refresh, never from a render.
  #
  # Idempotent: run it ten times and the answer, the freeze count and the set
  # of spent freezes are identical.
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
      # Locked: two recounts running at once (the nightly sweep and a
      # participant's refresh, say) would each read the same days, walk them,
      # and the last write would win — a `longest_streak_days` peak computed
      # against a shorter history can be lost for good, because it never
      # recomputes upward. One writer at a time makes last-writer-wins safe.
      # Freeze spends are derived from the days themselves, so they self-heal.
      @user.with_lock do
        # `reload`: the caller has usually just written a day, and a cached
        # association would count the world before the thing that triggered this.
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

    # One per calendar week with real work in it, minus what has been spent.
    # Derived rather than incremented, so running twice cannot pay twice.
    def freezes_available(days)
      earned = days.reject(&:day_frozen?).map { |day| day.on.strftime("%G-%V") }.uniq.size
      spent = days.count(&:day_frozen?)

      (earned - spent).clamp(0, MAX_FREEZES)
    end

    # Backwards from today, which is allowed to be empty: a streak that breaks
    # at breakfast punishes somebody for the time of day.
    #
    # A gap is held rather than paid for on sight, and only becomes a spent
    # freeze once a qualified day is found beyond it. Otherwise the walk off the
    # end of a first week would spend both freezes on days before they signed up.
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
