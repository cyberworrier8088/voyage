# frozen_string_literal: true

module Stats
  # The range and segment every section of the stats page is computed for.
  class Filter
    attr_reader :range, :segment, :source, :today

    def initialize(range: nil, segment: nil, source: nil, from: nil, to: nil,
                   today: Time.current.in_time_zone(TIME_ZONE).to_date)
      @segment = SEGMENTS.key?(segment) ? segment : "all"
      @source = source if source == NO_SOURCE || (source.present? && sources.include?(source))
      @today = today
      @range = RANGES.key?(range) ? range : DEFAULT_RANGE
      return unless custom?

      @from = parse_date(from)
      @to = parse_date(to)
      @range = DEFAULT_RANGE unless @from && @to && @from <= @to && @to <= today
    end

    def custom? = range == "custom"

    def starts_on
      @starts_on ||= case range
      when "today" then today
      when "yesterday" then today - 1
      when "all" then first_signup_on
      # A mistyped year would otherwise make one chart point per day back to it.
      when "custom" then [ @from, [ first_signup_on, @to ].min ].max
      else today - (range.to_i - 1)
      end
    end

    def ends_on
      case range
      when "yesterday" then today - 1
      when "custom" then @to
      else today
      end
    end

    def window = starts_on.in_time_zone(TIME_ZONE)..ends_on.in_time_zone(TIME_ZONE).end_of_day

    def previous_window
      length = (ends_on - starts_on).to_i + 1
      (starts_on - length).in_time_zone(TIME_ZONE)..(starts_on - 1).in_time_zone(TIME_ZONE).end_of_day
    end

    def sources = @sources ||= Stats.sources

    # Staff and suspended accounts are left out of every figure.
    def users
      scope = User.where(role: :participant, suspended_at: nil)
      scope = scope.where(utm_source: source == NO_SOURCE ? nil : source) if source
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

    def cache_key = [ segment, source, starts_on.iso8601, ends_on.iso8601, today.iso8601 ]

    def to_params
      dates = custom? ? { from: starts_on.iso8601, to: ends_on.iso8601 } : {}
      { range: range, segment: segment, source: source, **dates }.compact
    end

    private

    def first_signup_on
      first = User.minimum(:created_at)
      first ? first.in_time_zone(TIME_ZONE).to_date : today
    end

    def parse_date(value)
      Date.iso8601(value.to_s)
    rescue ArgumentError
      nil
    end
  end
end
