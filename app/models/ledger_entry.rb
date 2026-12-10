# frozen_string_literal: true

class LedgerEntry < ApplicationRecord
  belongs_to :user
  belongs_to :source, polymorphic: true, optional: true
  belongs_to :actor, class_name: "User", optional: true

  # Gaps in the integers (6, 8) are retired kinds; don't reuse them.
  enum :kind, {
    onboarding_completed: 0,
    first_project_created: 1,
    shipped: 2,
    reshipped: 3,
    approved: 4,
    devlogged: 5,
    granted: 7,
    high_quality: 9,
    campaign_completed: 10,
    approval_reversed: 11,
    quality_reversed: 12,
    devlog_reversed: 13,
    slack_drop: 14,
    circuit_completed: 15,
    circuit_reversed: 16,
    rainbow_pot: 17,
    weekly_quest: 18,
    weekly_quest_reversed: 19,
    campaign_step_completed: 20,
    circuit_streak_bonus: 21,
    circuit_streak_bonus_reversed: 22
  }, validate: true

  REVERSALS = {
    "approved" => "approval_reversed",
    "high_quality" => "quality_reversed",
    "devlogged" => "devlog_reversed",
    "circuit_completed" => "circuit_reversed",
    "weekly_quest" => "weekly_quest_reversed",
    "circuit_streak_bonus" => "circuit_streak_bonus_reversed"
  }.freeze

  COIN_VALUES = {
    "onboarding_completed" => 3,
    "first_project_created" => 1,
    "shipped" => 0,
    "reshipped" => 0,
    "approved" => 0,
    "devlogged" => 2,
    "granted" => 0,
    "high_quality" => 0,
    "campaign_completed" => 0,
    "approval_reversed" => 0,
    "quality_reversed" => 0,
    "devlog_reversed" => 0,
    "slack_drop" => SlackDrop::COINS,
    "circuit_completed" => 0,
    "circuit_reversed" => 0,
    "rainbow_pot" => 2,
    "weekly_quest" => 0,
    "weekly_quest_reversed" => 0,
    "campaign_step_completed" => 0,
    "circuit_streak_bonus" => 0,
    "circuit_streak_bonus_reversed" => 0
  }.freeze

  GEM_VALUES = {
    "high_quality" => 1,
    "circuit_streak_bonus" => 1
  }.freeze

  # Not deduplicated: an admin paying the same person twice is two decisions.
  REPEATABLE = %w[granted].freeze
  MAX_ADJUSTMENT = 500

  INTERNAL_KINDS = [].freeze

  QUALIFYING = %w[onboarding_completed first_project_created shipped reshipped devlogged].freeze

  validates :coins, :gems, numericality: { only_integer: true }
  validates :coins, :gems, numericality: { greater_than_or_equal_to: 0 },
            unless: -> { reversal? || granted? }
  validates :coins, :gems, numericality: { less_than_or_equal_to: 0 }, if: :reversal?
  validates :coins, numericality: { other_than: 0 }, if: :granted?
  validates :coins, numericality: { in: -MAX_ADJUSTMENT..MAX_ADJUSTMENT,
                                    message: "must be between -#{MAX_ADJUSTMENT} and #{MAX_ADJUSTMENT}" },
            if: :granted?
  validates :reason, presence: true, if: :granted?
  validates :reason, length: { maximum: 500 }, allow_blank: true

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }
  scope :readable, -> { where.not(kind: INTERNAL_KINDS) }
  scope :oldest_first, -> { order(:created_at, :id) }

  # Immutable once written; corrections are new rows, not edits.
  def readonly? = persisted?

  def reversal? = REVERSALS.value?(kind.to_s)

  # Returns nil if already paid; a reversed grant pays again at the next generation, and the dedup race is settled by the unique index.
  def self.grant!(user:, kind:, source: nil, actor: nil, reason: nil, coins: nil, gems: nil,
                  once: nil)
    coins_for = COIN_VALUES.fetch(kind.to_s)
    gems_for = GEM_VALUES.fetch(kind.to_s, 0)
    once = !REPEATABLE.include?(kind.to_s) if once.nil?

    rows = where(user: user, kind: kind, source_type: source&.class&.name, source_id: source&.id)
    # The paid check and the next generation come from one read, so two concurrent grants pick the same generation and the index refuses one.
    generations = rows.pluck(:generation)
    return nil if once && live_generation?(rows, user: user, kind: kind, source: source, generations: generations)

    mark_the_day(user, kind)

    entry = begin
      # A savepoint, so a lost race inside a caller's transaction doesn't abort that transaction.
      transaction(requires_new: true) do
        create!(
          user: user, kind: kind, source: source, actor: actor, reason: reason,
          coins: coins || coins_for,
          gems: gems || gems_for,
          generation: (generations.max&.succ || 0)
        )
      end
    rescue ActiveRecord::RecordNotUnique
      return nil
    end

    user.forget_balances
    Badges.refresh!(user)

    Notices.grant(entry) if entry.granted?

    entry
  end

  # Negates one grant row; returns nil if that row was already reversed (the unique index settles races and double-clicks).
  # Locks the user so a shop order can't spend the coins between its balance check and this row.
  def self.reverse!(entry, actor:, reason: nil)
    transaction(requires_new: true) do
      User.lock.find(entry.user_id)
      create!(user: entry.user, kind: REVERSALS.fetch(entry.kind), source: entry.source,
              generation: entry.generation, coins: -entry.coins, gems: -entry.gems,
              actor: actor, reason: reason&.truncate(500))
    end.tap { entry.user.forget_balances }
  rescue ActiveRecord::RecordNotUnique
    nil
  end

  # The newest unreversed grant of this kind for the source, or nil.
  def self.live_grant(user:, kind:, source:)
    rows = where(user: user, kind: kind, source_type: source&.class&.name, source_id: source&.id)
    rows.order(:generation).to_a.reverse.find { |entry| !reversed?(entry) }
  end

  def self.reversed?(entry)
    exists?(user_id: entry.user_id, kind: REVERSALS.fetch(entry.kind), source_type: entry.source_type,
            source_id: entry.source_id, generation: entry.generation)
  end

  def self.mark_the_day(user, kind)
    return unless QUALIFYING.include?(kind.to_s)

    ActivityDay.record!(user: user, on: user.today, source: :act)
    # grant! refreshes badges once the entry exists.
    Streaks::Recount.call(user, refresh_badges: false)
  end
  private_class_method :mark_the_day

  def self.paid?(user:, kind:, source: nil)
    rows = where(user: user, kind: kind, source_type: source&.class&.name, source_id: source&.id)
    live_generation?(rows, user: user, kind: kind, source: source)
  end

  # A grant counts as paid only while some generation of it stands unreversed.
  def self.live_generation?(rows, user:, kind:, source:, generations: nil)
    generations ||= rows.pluck(:generation)
    reversal_kind = REVERSALS[kind.to_s]
    return generations.any? if reversal_kind.nil?

    reversed = where(user: user, kind: reversal_kind, source_type: source&.class&.name,
                     source_id: source&.id).pluck(:generation)
    (generations - reversed).any?
  end
  private_class_method :live_generation?

  # Coins from extras beyond this share of a member's approved shipping coins are held until more is approved.
  EXTRA_KINDS = %w[slack_drop rainbow_pot weekly_quest weekly_quest_reversed circuit_completed circuit_reversed].freeze
  SHIPPING_KINDS = %w[approved approval_reversed devlogged devlog_reversed].freeze
  EXTRAS_PERCENT = 15

  # Never more than the member has left after the shop, so a hold can't show as debt.
  def self.held_coins(extras:, shipping:, available:)
    [ [ extras - (shipping * EXTRAS_PERCENT).div(100), 0 ].max, [ available, 0 ].max ].min
  end

  def self.sum_of_kinds_sql(kinds)
    values = kinds.map { |kind| self.kinds.fetch(kind) }.join(", ")
    "COALESCE(SUM(ledger_entries.coins) FILTER (WHERE ledger_entries.kind IN (#{values})), 0)"
  end

  Balances = Data.define(:coins, :gems, :extras, :shipping)

  def self.balances_for(user)
    coins, gems, extras, shipping = where(user: user).pick(
      Arel.sql("COALESCE(SUM(coins), 0), COALESCE(SUM(gems), 0), " \
               "#{sum_of_kinds_sql(EXTRA_KINDS)}, #{sum_of_kinds_sql(SHIPPING_KINDS)}")
    )
    Balances.new(coins: coins, gems: gems, extras: extras, shipping: shipping)
  end
end
