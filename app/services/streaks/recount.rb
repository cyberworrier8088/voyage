# frozen_string_literal: true

module Streaks
  # Walks a participant's activity days backwards and writes the answer to
  # their row.
  #
  # This is the one number in the progression layer that is stored rather than
  # summed on the spot, and the reason is that computing it *writes*: a missed
  # day may spend a freeze, and a freeze spend is a fact that has to be
  # recorded, not recalculated differently next time. A page render must never
  # do that, so this runs from the Hackatime refresh and from acts, and never
  # from a request.
  #
  # Everything it reads is idempotent. Run it ten times and the answer, the
  # freeze count and the set of spent freezes are identical — the spends it
  # would make are already rows, and it finds them rather than making them
  # again.
  class Recount
    # Two in hand, and no more. A stockpile is a streak that cannot break,
    # which is a streak that means nothing.
    MAX_FREEZES = 2

    def self.call(user) = new(user).call

    def initialize(user)
      @user = user
      @threshold = Setting.current.streak_threshold_seconds
      @start_on = user.counting_start_on
      @today = user.today
    end

    def call
      # `reload` and not the loaded association: the caller may have written
      # days a moment ago — an act does exactly that — and a cached association
      # would count the world as it was before the thing that triggered this.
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

      # A streak badge is a question about `longest_streak_days`, which only
      # this method ever moves.
      Badges.refresh!(@user)

      current
    end

    private

    # One per calendar week in which they did something real, minus what has
    # already been spent, capped. Derived rather than incremented, so there is
    # no counter to drift and no way to run this twice and be paid twice.
    def freezes_available(days)
      earned = days.reject(&:day_frozen?).map { |day| day.on.strftime("%G-%V") }.uniq.size
      spent = days.count(&:day_frozen?)

      (earned - spent).clamp(0, MAX_FREEZES)
    end

    # Backwards from today. Today itself is allowed to be empty — the day is
    # not over, and a streak that breaks at breakfast because you have not
    # started yet is punishing somebody for the time of day.
    #
    # A gap is held rather than paid for on sight, and only becomes a spent
    # freeze once a qualified day is found beyond it. Otherwise the walk off
    # the end of somebody's first week would spend both freezes covering days
    # before they had even signed up — a freeze is for bridging a run, and a
    # gap with nothing behind it is where the run started.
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
          # Covered by a freeze spent on an earlier run. It costs nothing now:
          # it was paid for once.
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

    # Returns how many freezes this actually cost.
    def spend(gaps)
      gaps.count do |date, already_frozen|
        next false if already_frozen

        ActivityDay.record!(user: @user, on: date, source: :frozen)
        true
      end
    end

    # Nothing before the day their time started counting. A streak that reaches
    # back past the window the program pays attention to is counting days
    # nobody agreed to count.
    def in_window?(date) = @start_on.blank? || date >= @start_on
  end
end
