# frozen_string_literal: true

module Stats
  # Members who signed up in the range, how far each one got, and how they arrived.
  class Funnel
    Step = Data.define(:key, :label, :count, :conversion, :median_days)

    STEPS = {
      signed_up: "Signed up",
      onboarded: "Finished onboarding",
      tutorial_started: "Started the tutorial",
      hackatime: "Linked Hackatime",
      tutorial_finished: "Finished the tutorial",
      stickers: "Claimed or skipped the stickers",
      tour: "Took the tour",
      campaign: "Joined a campaign",
      project: "Created a project",
      tracked_1h: "Tracked 1h+",
      tracked_5h: "Tracked 5h+",
      tracked_10h: "Tracked 10h+",
      devlog: "Wrote a devlog",
      shipped: "Shipped",
      approved: "Got an approval",
      ordered: "Ordered from the shop"
    }.freeze

    TRACKED_HOURS = { tracked_1h: 1, tracked_5h: 5, tracked_10h: 10 }.freeze

    ONBOARDING = {
      "character" => "Stopped at the experience question",
      "first_project" => "Stopped at the quest or username",
      "skipped" => "Skipped the story",
      "finished" => "Finished the story"
    }.freeze

    FIRST_PROJECT = {
      "tutorial_finished" => "Finished the tutorial",
      "first_project_question_shown" => "Saw the project question",
      "first_project_idea_yes" => "Answered \"Yes!\"",
      "first_project_idea_no" => "Answered \"Not yet :(\"",
      "first_project_starter_picked" => "Picked a starter idea",
      "first_project_form_shown" => "Saw the project form",
      "first_project_form_invalid" => "Form failed validation",
      "created" => "Created the project"
    }.freeze

    BEFORE_SIGNUP = {
      "landing_viewed" => "Visited the landing page",
      "email_entered" => "Entered an email",
      "story_skipped" => "Skipped the story",
      "username_claimed" => "Picked a username",
      "experience_answered" => "Answered the experience question",
      "quest_accepted" => "Accepted the first quest",
      "sign_in_shown" => "Saw the sign-in form",
      "signed_up" => "Created an account"
    }.freeze

    TIMED_STEPS =%i[onboarded tutorial_finished hackatime project devlog].freeze
    TIMED_HOURS = [ 1, 24 ].freeze

    TOP_REFERRERS = 5

    def self.call(filter) = Stats.fetch(:signup_funnel, filter) { new(filter).to_h }

    def initialize(filter)
      @filter = filter
    end

    def to_h
      { steps: steps, onboarding: onboarding, referrals: referrals, first_project: first_project, timing: timing,
        before_signup: before_signup }
    end

    private

    attr_reader :filter

    def steps
      # Steps are not strictly nested (the tour and tutorial can be skipped), so each is a share of all signups.
      STEPS.map do |key, label|
        times = reached.fetch(key)
        days = times.filter_map { |id, at| (at - signed_up.fetch(id)) / 1.day if at }
        Step.new(key: key, label: label, count: times.size,
                 conversion: Stats.ratio(times.size, signed_up.size),
                 median_days: key == :signed_up ? nil : Stats.median(days)&.round(1))
      end
    end

    def signed_up = @signed_up ||= cohort.pluck(:id, :created_at).to_h

    def reached = @reached ||= { signed_up: signed_up, **reached_by(cohort, STEPS.keys - [ :signed_up ]) }

    # When each member first reached each step. A member who reached one at an unrecorded time maps to nil.
    def reached_by(members, keys)
      ids = members.select(:id)
      {
        onboarded: -> { members.where(onboarding_step: :done).pluck(:id, :onboarded_at).to_h },
        campaign: -> { CampaignEnrollment.where(user_id: ids).group(:user_id).minimum(:created_at) },
        tutorial_started: -> { Project.where(tutorial: true, user_id: ids).group(:user_id).minimum(:created_at) },
        tutorial_finished: -> {
          Project.where(tutorial: true, user_id: ids).where.not(shipped_at: nil).group(:user_id).minimum(:shipped_at)
        },
        stickers: -> { stickers_settled(members) },
        tour: -> { members.where.not(tour_seen_at: nil).pluck(:id, :tour_seen_at).to_h },
        hackatime: -> { members.where.not(hackatime_access_token: nil).pluck(:id, :hackatime_connected_at).to_h },
        project: -> { Project.real.where(user_id: ids).group(:user_id).minimum(:created_at) },
        devlog: -> { Devlog.where(user_id: ids).group(:user_id).minimum(:created_at) },
        shipped: -> { Project.real.where(user_id: ids).where.not(shipped_at: nil).group(:user_id).minimum(:shipped_at) },
        approved: -> { LedgerEntry.approved.where(user_id: ids).group(:user_id).minimum(:created_at) },
        ordered: -> {
          ShopOrder.left_joins(:shop_item).where(user_id: ids, shop_items: { tutorial_reward: [ false, nil ] })
                   .group(:user_id).minimum(:created_at)
        },
        **TRACKED_HOURS.transform_values { |hours| -> { tracked_at_least(hours, ids) } }
      }.slice(*keys).transform_values(&:call)
    end

    # Either total can be low: link totals only refresh when the member uses the project, and coding days
    # aren't recounted when another Hackatime project is linked. Neither records when the total was reached.
    def tracked_at_least(hours, ids)
      linked = HackatimeLink.joins(:project).where(projects: { user_id: ids }).group("projects.user_id").sum(:counted_seconds)
      daily = CodingDay.where(user_id: ids).group(:user_id).sum(:seconds)
      linked.merge(daily) { |_id, *totals| totals.max }.select { |_id, seconds| seconds >= hours.hours }.transform_values { nil }
    end

    def stickers_settled(members)
      claimed = ShopOrder.counted.joins(:shop_item)
                         .where(user_id: members.select(:id), shop_items: { tutorial_reward: true })
                         .group(:user_id).minimum(:created_at)
      declined = members.where.not(tutorial_reward_declined_at: nil).pluck(:id, :tutorial_reward_declined_at).to_h
      claimed.merge(declined) { |_id, claimed_at, declined_at| [ claimed_at, declined_at ].min }
    end

    def onboarding
      rows = cohort.pluck(:onboarding_step, :onboarding_skipped_at)
      counts = rows.map do |step, skipped_at|
        next step unless step == "done"

        skipped_at ? "skipped" : "finished"
      end.tally
      ONBOARDING.keys.index_with { |key| counts.fetch(key, 0) }
    end

    def referrals
      referred = cohort.where.not(referrer_id: nil)
      top = referred.group(:referrer_id).order(Arel.sql("COUNT(*) DESC")).limit(TOP_REFERRERS).count
      names = User.where(id: top.keys).to_h { |user| [ user.id, user.display_name ] }
      total = referred.count
      { count: total, share: Stats.ratio(total, cohort.count),
        top: top.filter_map { |id, count| names[id] && { id: id, name: names[id], count: count } } }
    end

    # Steps on the first project page are only recorded from FunnelEvent.tracked_since, so earlier signups are left out.
    def first_project
      since = FunnelEvent.tracked_since
      members = since ? cohort.where(created_at: since..) : cohort.none
      ids = members.select(:id)
      counts = FunnelEvent.where(user_id: ids).group(:key).count.merge(
        "tutorial_finished" => Project.where(tutorial: true, user_id: ids).where.not(shipped_at: nil).distinct.count(:user_id),
        "created" => Project.real.where(user_id: ids).distinct.count(:user_id)
      )
      total = members.count
      { since: since, members: total,
        rows: FIRST_PROJECT.map { |key, label| { label: label, count: counts.fetch(key, 0), share: Stats.ratio(counts.fetch(key, 0), total) } } }
    end

    # Signed-out visitors have no member attributes, so a member segment can't apply to them.
    def before_signup
      return if filter.segment != "all"

      counts = SignupStepCount.where(on: filter.starts_on..filter.ends_on)
      counts = counts.where(utm_source: filter.source == NO_SOURCE ? "" : filter.source) if filter.source
      since = SignupStepCount.minimum(:on)
      totals = counts.group(:key).sum(:visitors)
      totals["signed_up"] = cohort.where(created_at: since.in_time_zone(TIME_ZONE)..).count if since
      top = totals["landing_viewed"].to_i
      { since: since, any: totals.except("signed_up").values.sum.positive?,
        rows: BEFORE_SIGNUP.map { |key, label| { label: label, count: totals.fetch(key, 0), share: Stats.ratio(totals.fetch(key, 0), top) } } }
    end

    def timing
      previous_members = filter.users.where(created_at: filter.previous_window)
      current = within_hours(signed_up, reached)
      previous = within_hours(previous_members.pluck(:id, :created_at).to_h, reached_by(previous_members, TIMED_STEPS))
      TIMED_STEPS.map { |key| { label: STEPS.fetch(key), current: current.fetch(key), previous: previous.fetch(key) } }
    end

    # Only members who signed up at least that many hours ago can be counted either way.
    def within_hours(signups, times_by_step)
      TIMED_STEPS.index_with do |key|
        times = times_by_step.fetch(key)
        TIMED_HOURS.index_with do |hours|
          old_enough = signups.select { |id, at| at <= hours.hours.ago && !(times.key?(id) && times[id].nil?) }
          hits = old_enough.count { |id, at| times[id] && times[id] - at <= hours.hours }
          { hits: hits, eligible: old_enough.size, ratio: Stats.ratio(hits, old_enough.size) }
        end
      end
    end

    def cohort = filter.users.where(created_at: filter.window)
  end
end
