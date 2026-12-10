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
      devlog: "Wrote a devlog",
      shipped: "Shipped",
      approved: "Got an approval",
      ordered: "Ordered from the shop"
    }.freeze

    ONBOARDING = {
      "character" => "Stopped at the experience question",
      "first_project" => "Stopped at the quest or username",
      "skipped" => "Skipped the story",
      "finished" => "Finished the story"
    }.freeze

    TOP_REFERRERS = 5

    def self.call(filter) = Stats.fetch(:signup_funnel, filter) { new(filter).to_h }

    def initialize(filter)
      @filter = filter
    end

    def to_h = { steps: steps, onboarding: onboarding, referrals: referrals }

    private

    attr_reader :filter

    def steps
      signed_up = cohort.pluck(:id, :created_at).to_h
      reached = {
        signed_up: signed_up,
        onboarded: cohort.where(onboarding_step: :done).pluck(:id, :onboarded_at).to_h,
        campaign: CampaignEnrollment.where(user_id: ids).group(:user_id).minimum(:created_at),
        tutorial_started: Project.where(tutorial: true, user_id: ids).group(:user_id).minimum(:created_at),
        tutorial_finished: Project.where(tutorial: true, user_id: ids).where.not(shipped_at: nil)
                                  .group(:user_id).minimum(:shipped_at),
        stickers: stickers_settled,
        tour: cohort.where.not(tour_seen_at: nil).pluck(:id, :tour_seen_at).to_h,
        hackatime: cohort.where.not(hackatime_access_token: nil).pluck(:id, :hackatime_connected_at).to_h,
        project: Project.real.where(user_id: ids).group(:user_id).minimum(:created_at),
        devlog: Devlog.where(user_id: ids).group(:user_id).minimum(:created_at),
        shipped: Project.real.where(user_id: ids).where.not(shipped_at: nil).group(:user_id).minimum(:shipped_at),
        approved: LedgerEntry.approved.where(user_id: ids).group(:user_id).minimum(:created_at),
        ordered: ShopOrder.left_joins(:shop_item).where(user_id: ids, shop_items: { tutorial_reward: [ false, nil ] })
                          .group(:user_id).minimum(:created_at)
      }

      # Steps are not strictly nested (the tour and tutorial can be skipped), so each is a share of all signups.
      STEPS.map do |key, label|
        times = reached.fetch(key)
        days = times.filter_map { |id, at| (at - signed_up.fetch(id)) / 1.day if at }
        Step.new(key: key, label: label, count: times.size,
                 conversion: Stats.ratio(times.size, signed_up.size),
                 median_days: key == :signed_up ? nil : Stats.median(days)&.round(1))
      end
    end

    def stickers_settled
      claimed = ShopOrder.counted.joins(:shop_item).where(user_id: ids, shop_items: { tutorial_reward: true })
                         .group(:user_id).minimum(:created_at)
      declined = cohort.where.not(tutorial_reward_declined_at: nil).pluck(:id, :tutorial_reward_declined_at).to_h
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

    def cohort = filter.users.where(created_at: filter.window)

    def ids = cohort.select(:id)
  end
end
