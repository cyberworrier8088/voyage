# frozen_string_literal: true

module Stats
  # The range and segment every section of the stats page is computed for.
  class Filter
    attr_reader :range, :segment, :today

    def initialize(range: nil, segment: nil, today: Time.current.in_time_zone(TIME_ZONE).to_date)
      @range = RANGES.key?(range) ? range : "30d"
      @segment = SEGMENTS.key?(segment) ? segment : "all"
      @today = today
    end

    def days = RANGES.fetch(range)

    def all_time? = days.nil?

    def starts_on
      return today - (days - 1) if days

      first = User.minimum(:created_at)
      first ? first.in_time_zone(TIME_ZONE).to_date : today
    end

    def window = starts_on.in_time_zone(TIME_ZONE)..today.in_time_zone(TIME_ZONE).end_of_day

    def previous_window
      length = (today - starts_on).to_i + 1
      (starts_on - length).in_time_zone(TIME_ZONE)..(starts_on - 1).in_time_zone(TIME_ZONE).end_of_day
    end

    # Staff and suspended accounts are left out of every figure.
    def users
      scope = User.where(role: :participant, suspended_at: nil)
      case segment
      when "hackatime" then scope.where.not(hackatime_access_token: nil)
      when "no_hackatime" then scope.where(hackatime_access_token: nil)
      when "circuit" then scope.where(id: CircuitMembership.active.select(:user_id))
      when "no_circuit" then scope.where.not(id: CircuitMembership.active.select(:user_id))
      when "experienced", "beginner", "unsure" then scope.where(experience_level: segment)
      when "skipped_onboarding" then scope.where.not(onboarding_skipped_at: nil)
      when "referred" then scope.where.not(referrer_id: nil)
      else scope
      end
    end

    def cache_key = [ range, segment, today.iso8601 ]

    def to_params = { range: range, segment: segment }
  end
end
