# frozen_string_literal: true

# Append-only: corrections are new rows, never edits. A reversal row negates
# one grant row 1:1 (same user/kind-pair/source/generation, negative amounts),
# and an admin `granted` adjustment may be negative, so totals can dip.
# Effort is paid too, not just outcome (`reshipped` pays for resubmitting
# after a verdict). Never driven by tracked seconds, to avoid turning review
# evidence into currency.
class LedgerEntry < ApplicationRecord
  belongs_to :user
  belongs_to :source, polymorphic: true, optional: true
  belongs_to :actor, class_name: "User", optional: true

  # Gaps in the integers (6, 8) are retired kinds; don't reuse them.
  enum :kind, {
    onboarding_completed: 0,   # finished onboarding, which ends with the walkthrough
    first_project_created: 1,  # started their first submission
    shipped: 2,                # shipped for review
    reshipped: 3,              # shipped again after a verdict
    approved: 4,               # a reviewer said yes
    devlogged: 5,              # a devlog was validated
    granted: 7,                # an admin decided this was worth something
    high_quality: 9,           # a reviewer called the work good, not just done
    campaign_completed: 10,    # beat a campaign; gems set per campaign
    approval_reversed: 11,     # an admin reverted the approval; negates `approved`
    quality_reversed: 12,      # negates `high_quality` on revert
    devlog_reversed: 13        # negates a `devlogged` payout on revert
  }, validate: true

  # grant kind => the kind that negates it. Per-kind reversal kinds keep two
  # reversals of different grants on the same source from colliding on the
  # unique index.
  REVERSALS = {
    "approved" => "approval_reversed",
    "high_quality" => "quality_reversed",
    "devlogged" => "devlog_reversed"
  }.freeze

  # kind => coins.
  COIN_VALUES = {
    "onboarding_completed" => 10,
    "first_project_created" => 10,
    "shipped" => 25,
    "reshipped" => 15,
    "approved" => 40,
    "devlogged" => 12,
    "granted" => 0, # admin names the number
    "high_quality" => 0, # paid in gems only, see GEM_VALUES
    "campaign_completed" => 0, # paid in gems only, the campaign names the number
    "approval_reversed" => 0, # reversal amounts always copied from the negated row
    "quality_reversed" => 0,
    "devlog_reversed" => 0
  }.freeze

  GEM_VALUES = {
    "high_quality" => 1
  }.freeze

  # Not deduplicated: an admin paying the same person twice is two decisions.
  REPEATABLE = %w[granted].freeze

  # Kinds written only so an internal quest has a timestamp; hidden from coins
  # page and noticeboard. Adding one needs a `0` in COIN_VALUES too.
  INTERNAL_KINDS = [].freeze

  # Acts that count toward a streak. `approved`, `granted`, and `high_quality`
  # are excluded: those land on someone else's clock (reviewer/admin), not
  # the participant's.
  QUALIFYING = %w[onboarding_completed first_project_created shipped reshipped devlogged].freeze

  validates :coins, :gems, numericality: { only_integer: true }
  # `granted` may go negative too: an admin adjustment can take coins away.
  validates :coins, :gems, numericality: { greater_than_or_equal_to: 0 },
            unless: -> { reversal? || granted? }
  validates :coins, :gems, numericality: { less_than_or_equal_to: 0 }, if: :reversal?
  validates :reason, presence: true, if: :granted?
  validates :reason, length: { maximum: 500 }, allow_blank: true

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }
  scope :readable, -> { where.not(kind: INTERNAL_KINDS) }
  scope :oldest_first, -> { order(:created_at, :id) }

  # Immutable once written; corrections are new rows, not edits.
  def readonly? = persisted?

  def reversal? = REVERSALS.value?(kind.to_s)

  # --- Writing one -------------------------------------------------------

  # Returns nil if already paid for. A grant whose earlier generation was
  # reversed pays again at the next generation. The dedup check races safely:
  # on a tie, the unique index rejects the loser's insert, caught below as
  # "already paid".
  def self.grant!(user:, kind:, source: nil, actor: nil, reason: nil, coins: nil, gems: nil,
                  once: nil)
    coins_for = COIN_VALUES.fetch(kind.to_s)
    gems_for = GEM_VALUES.fetch(kind.to_s, 0)
    once = !REPEATABLE.include?(kind.to_s) if once.nil?

    rows = where(user: user, kind: kind, source_type: source&.class&.name, source_id: source&.id)
    return nil if once && live_generation?(rows, user: user, kind: kind, source: source)

    mark_the_day(user, kind)

    entry = begin
      create!(
        user: user, kind: kind, source: source, actor: actor, reason: reason,
        coins: coins || coins_for,
        gems: gems || gems_for,
        generation: (rows.maximum(:generation)&.succ || 0)
      )
    rescue ActiveRecord::RecordNotUnique
      # Lost a race against a concurrent grant of the same act; mark_the_day
      # above is idempotent, so nothing to unwind.
      return nil
    end

    Badges.refresh!(user)

    # `granted` is the only kind that can happen off-page, so it's the only
    # one that notifies from here.
    Notices.grant(entry) if entry.granted?

    entry
  end

  # Negates one grant row. Returns the reversal row, or nil when that row was
  # already reversed (the unique index settles races and double-clicks).
  # The reason is truncated to the column's limit; the full text lives on the
  # `reverted` project event.
  def self.reverse!(entry, actor:, reason: nil)
    create!(user: entry.user, kind: REVERSALS.fetch(entry.kind), source: entry.source,
            generation: entry.generation, coins: -entry.coins, gems: -entry.gems,
            actor: actor, reason: reason&.truncate(500))
  rescue ActiveRecord::RecordNotUnique
    nil
  end

  # Recounted here (a write path), never on render.
  def self.mark_the_day(user, kind)
    return unless QUALIFYING.include?(kind.to_s)

    ActivityDay.record!(user: user, on: user.today, source: :act)
    Streaks::Recount.call(user)
  end
  private_class_method :mark_the_day

  def self.paid?(user:, kind:, source: nil)
    rows = where(user: user, kind: kind, source_type: source&.class&.name, source_id: source&.id)
    live_generation?(rows, user: user, kind: kind, source: source)
  end

  # A grant counts as paid only while some generation of it stands unreversed.
  def self.live_generation?(rows, user:, kind:, source:)
    reversal_kind = REVERSALS[kind.to_s]
    return rows.exists? if reversal_kind.nil?

    reversed = where(user: user, kind: reversal_kind, source_type: source&.class&.name,
                     source_id: source&.id).pluck(:generation)
    (rows.pluck(:generation) - reversed).any?
  end
  private_class_method :live_generation?

  # --- Reading them ------------------------------------------------------

  def self.coins_for(user) = where(user: user).sum(:coins)

  def self.gems_for(user) = where(user: user).sum(:gems)
end
