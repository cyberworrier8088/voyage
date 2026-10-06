# frozen_string_literal: true

module Stats
  # Who stopped coming back, who returned, and where in the program the lapsed members stopped.
  class Churn
    WEEKS = 12
    LAPSED_AFTER = 14
    LOOKBACK = 30

    def self.call(filter) = Stats.fetch(:churn, filter) { new(filter).to_h }

    def initialize(filter)
      @filter = filter
      @today = filter.today
    end

    def to_h = { weeks: weeks, lapsed: lapsed_ids.size, lapsed_by_stage: lapsed_by_stage }

    private

    attr_reader :filter, :today

    def user_ids = filter.users.select(:id)

    # A week's churn: members active the week before who did not come back this week.
    def weeks
      first = today.beginning_of_week - (WEEKS * 7)
      week = Arel.sql("date_trunc('week', visit_days.on)::date")
      by_week = VisitDay.where(user_id: user_ids, on: first..today).group(week)
                        .pluck(week, Arel.sql("array_agg(DISTINCT user_id)"))
                        .to_h { |starts_on, ids| [ starts_on.to_date, ids.to_set ] }
      seen_before = Set.new
      (0..WEEKS).map { |n| first + (n * 7) }.each_cons(2).map do |last_week, this_week|
        previous = by_week.fetch(last_week, Set.new)
        seen_before |= previous
        current = by_week.fetch(this_week, Set.new)
        { starts_on: this_week, active: current.size, previous: previous.size,
          churned: (previous - current).size, churn_rate: Stats.ratio((previous - current).size, previous.size),
          resurrected: (current - previous).count { |id| seen_before.include?(id) } }
      end
    end

    def lapsed_ids
      @lapsed_ids ||= begin
        recent = VisitDay.where(user_id: user_ids, on: (today - LAPSED_AFTER + 1)..today).select(:user_id)
        VisitDay.where(user_id: user_ids, on: (today - LAPSED_AFTER - LOOKBACK + 1)..(today - LAPSED_AFTER))
                .where.not(user_id: recent).distinct.pluck(:user_id)
      end
    end

    def lapsed_by_stage
      statuses = Project.kept.where(user_id: lapsed_ids).group(:user_id).pluck(:user_id, Arel.sql("array_agg(DISTINCT status)")).to_h
      stages = lapsed_ids.map { |id| stage(statuses.fetch(id, [])) }
      %w[no_project draft in_review rejected approved].index_with { |key| stages.count(key) }
    end

    def stage(statuses)
      names = statuses.map { |value| Project.statuses.key(value) }
      if names.include?("approved") then "approved"
      elsif names.include?("submitted") then "in_review"
      elsif names.include?("rejected") then "rejected"
      elsif names.include?("draft") then "draft"
      else "no_project"
      end
    end
  end
end
