# frozen_string_literal: true

# States worth a message. Each is synced to Airtable as a timestamp so Loops can filter on it.
module WinBack
  Trigger = Data.define(:key, :airtable_field, :slack, :user_ids)

  # Upper bounds, so the first sweep after deploy doesn't message every long-gone account at once.
  LOOK_BACK = 30.days
  LOOK_BACK_UNSPENT = 60.days

  LAPSED_AFTER = 7.days
  UNLINKED_AFTER = 3.days
  CIRCUIT_DAYS_LEFT = 2
  UNSPENT_AFTER = 14.days
  SLACK_AT_MOST_EVERY = 7.days

  def self.eligible = User.where(suspended_at: nil, onboarding_step: :done)

  TRIGGERS = [
    Trigger.new(
      key: "lapsed_with_draft", airtable_field: "voyageLapsedWithDraft", slack: true,
      user_ids: lambda {
        eligible.where(id: Project.draft.select(:user_id))
                .where(id: VisitDay.where(on: LOOK_BACK.ago.to_date..).select(:user_id))
                .where.not(id: VisitDay.where(on: LAPSED_AFTER.ago.to_date..).select(:user_id))
                .pluck(:id)
      }
    ),
    # No Slack here: HackatimeNudgeJob already reminds members who never connected.
    Trigger.new(
      key: "hackatime_unlinked", airtable_field: "voyageHackatimeUnlinked", slack: false,
      user_ids: lambda {
        eligible.where(created_at: ..UNLINKED_AFTER.ago, hackatime_access_token: nil).pluck(:id)
      }
    ),
    Trigger.new(
      key: "hackatime_expired", airtable_field: "voyageHackatimeExpired", slack: true,
      user_ids: lambda {
        eligible.where.not(hackatime_access_token: nil)
                .where(hackatime_token_expires_at: LOOK_BACK.ago..Time.current)
                .pluck(:id)
      }
    ),
    Trigger.new(
      key: "circuit_short_hours", airtable_field: "voyageCircuitShortHours", slack: true,
      user_ids: lambda {
        next [] if CircuitWeek.days_left_now > CIRCUIT_DAYS_LEFT

        CircuitWeekMember.counted.where(logged_at: nil)
                         .joins(:circuit_week).where(circuit_weeks: { starts_on: CircuitWeek.current_starts_on })
                         .where(user_id: eligible.select(:id))
                         .distinct.pluck(:user_id)
      }
    ),
    Trigger.new(
      key: "coins_unspent", airtable_field: "voyageCoinsUnspent", slack: true,
      user_ids: lambda {
        cheapest = ShopItem.active.with_region_data.filter_map(&:cheapest_price).min
        next [] if cheapest.nil?

        approved = LedgerEntry.approved.group(:user_id)
                              .having("MAX(created_at) BETWEEN ? AND ?", LOOK_BACK_UNSPENT.ago, UNSPENT_AFTER.ago)
        eligible.where(id: approved.select(:user_id))
                .where.not(id: ShopOrder.where(created_at: UNSPENT_AFTER.ago..).select(:user_id))
                .select { |user| user.spendable_coins >= cheapest }
                .map(&:id)
      }
    )
  ].freeze

  KEYS = TRIGGERS.map(&:key).freeze
  BY_KEY = TRIGGERS.index_by(&:key).freeze

  def self.find(key) = BY_KEY.fetch(key.to_s)
end
