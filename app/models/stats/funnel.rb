# frozen_string_literal: true

module Stats
  # Members who signed up in the range, and how far each one got.
  class Funnel
    Step = Data.define(:key, :label, :count, :conversion, :median_days)

    STEPS = {
      signed_up: "Signed up",
      onboarded: "Finished onboarding",
      hackatime: "Linked Hackatime",
      project: "Created a project",
      devlog: "Wrote a devlog",
      shipped: "Shipped",
      approved: "Got an approval",
      ordered: "Ordered from the shop"
    }.freeze

    def self.call(filter) = Stats.fetch(:funnel, filter) { new(filter).steps }

    def initialize(filter)
      @filter = filter
    end

    def steps
      signed_up = cohort.pluck(:id, :created_at).to_h
      reached = {
        signed_up: signed_up,
        onboarded: cohort.where(onboarding_step: :done).pluck(:id).index_with(nil),
        hackatime: cohort.where.not(hackatime_access_token: nil).pluck(:id).index_with(nil),
        project: Project.where(user_id: ids).group(:user_id).minimum(:created_at),
        devlog: Devlog.where(user_id: ids).group(:user_id).minimum(:created_at),
        shipped: Project.where(user_id: ids).where.not(shipped_at: nil).group(:user_id).minimum(:shipped_at),
        approved: LedgerEntry.approved.where(user_id: ids).group(:user_id).minimum(:created_at),
        ordered: ShopOrder.where(user_id: ids).group(:user_id).minimum(:created_at)
      }

      # Steps are not strictly nested (Hackatime is optional to ship), so each is a share of all signups.
      STEPS.map do |key, label|
        times = reached.fetch(key)
        days = times.filter_map { |id, at| (at - signed_up.fetch(id)) / 1.day if at }
        Step.new(key: key, label: label, count: times.size,
                 conversion: Stats.ratio(times.size, signed_up.size),
                 median_days: key == :signed_up ? nil : Stats.median(days)&.round(1))
      end
    end

    private

    attr_reader :filter

    def cohort = filter.users.where(created_at: filter.window)

    def ids = cohort.select(:id)
  end
end
