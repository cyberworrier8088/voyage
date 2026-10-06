# frozen_string_literal: true

module Stats
  # Weekly signup cohorts and the share of each that came back in later weeks.
  class Retention
    WEEKS = 8

    # Each window is [first day, last day] after signup; a member counts once they have had the whole window.
    WINDOWS = {
      next_day: [ 1, 1 ],
      week_two: [ 7, 13 ],
      month_two: [ 30, 59 ]
    }.freeze

    Cohort = Data.define(:week, :size, :returned) # returned[i] = share active in week i after signup

    def self.call(filter) = Stats.fetch(:retention, filter) { new(filter).to_h }

    def initialize(filter)
      @filter = filter
      @today = filter.today
    end

    def to_h = { windows: windows, cohorts: cohorts }

    private

    attr_reader :filter, :today

    # In the member's own time zone, to line up with visit days.
    def signups
      @signups ||= filter.users.where(created_at: filter.window).pluck(:id, :created_at, :time_zone)
                         .to_h { |id, at, zone| [ id, at.in_time_zone(ActiveSupport::TimeZone[zone.to_s] || "UTC").to_date ] }
    end

    def visit_offsets
      @visit_offsets ||= VisitDay.where(user_id: signups.keys).pluck(:user_id, :on)
                                 .each_with_object(Hash.new { |h, k| h[k] = Set.new }) do |(id, on), offsets|
        offsets[id] << (on - signups.fetch(id)).to_i
      end
    end

    def windows
      WINDOWS.to_h do |key, (from, to)|
        eligible = signups.select { |_, day| day + to <= today }.keys
        came_back = eligible.count { |id| visit_offsets[id].any? { |offset| offset.between?(from, to) } }
        [ key, { ratio: Stats.ratio(came_back, eligible.size), eligible: eligible.size } ]
      end
    end

    def cohorts
      signups.group_by { |_, day| day.beginning_of_week }.sort.last(WEEKS).map do |week, members|
        ids = members.map(&:first)
        weeks_seen = ((today - members.map(&:last).max).to_i - 6) / 7
        returned = (1..[ weeks_seen, WEEKS ].min).map do |n|
          active = ids.count { |id| visit_offsets[id].any? { |offset| offset.between?(n * 7, n * 7 + 6) } }
          Stats.ratio(active, ids.size)
        end
        Cohort.new(week: week, size: ids.size, returned: returned)
      end
    end
  end
end
