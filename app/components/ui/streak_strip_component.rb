# frozen_string_literal: true

module Ui
  # 7-day streak strip: oldest left, newest right. Pips show kept/frozen/missed/open.
  class StreakStripComponent < BaseComponent
    DAYS = 7

    def initialize(user:, label: true, **options)
      @user = user
      @label = label
      @options = options
    end

    private

    attr_reader :user

    def label? = @label

    def today = @today ||= user.today

    def window = @window ||= ((today - (DAYS - 1))..today).to_a

    def days
      @days ||= user.activity_days.where(on: window).index_by(&:on)
    end

    def threshold = @threshold ||= Setting.current.streak_threshold_seconds

    def state(on)
      day = days[on]

      return :open if day.nil? && on == today
      return :missed if day.nil?
      return :frozen if day.day_frozen?

      day.qualified?(threshold) ? :kept : (on == today ? :open : :missed)
    end

    def rise(index) = (0.45 + (0.55 * index / (DAYS - 1.0))).round(4)

    def pip_attrs(on, index)
      {
        class: "streak-strip__pip streak-strip__pip--#{state(on)}",
        style: "--pip-rise: #{rise(index)}",
        title: sentence(on),
        aria: { hidden: true }
      }
    end

    def sentence(on)
      day = on == today ? "Today" : on.strftime("%a %-d %b")

      case state(on)
      when :kept then "#{day}: kept."
      when :frozen then "#{day}: covered by a freeze."
      when :open then "#{day}: still open until midnight."
      else "#{day}: missed."
      end
    end

    def described
      kept = window.count { |on| state(on) == :kept }
      "#{user.streak_days} day streak. #{kept} of the last #{DAYS} days kept."
    end

    def wrapper_attrs
      merge_attrs("streak-strip", @options.merge(role: "img", aria: { label: described }))
    end
  end
end
