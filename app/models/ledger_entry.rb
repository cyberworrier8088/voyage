# frozen_string_literal: true

# One thing somebody earned. Appended, never altered. Three rules the rest of
# the progression layer is built on:
#
#   Standing only goes up. There is no negative entry; a mistake is corrected
#   by a new row explaining it. Everything downstream assumes a monotonic total.
#
#   Effort is paid, not only outcome. `reshipped` pays for taking a rejected
#   submission back up and sending it in again, which is the work a verdict
#   asks for.
#
#   Nothing is driven by tracked seconds. Paying for hours would turn the
#   evidence a reviewer judges on into currency.
class LedgerEntry < ApplicationRecord
  belongs_to :user
  belongs_to :source, polymorphic: true, optional: true
  belongs_to :actor, class_name: "User", optional: true

  # The integers are the stored values, so the gaps are the kinds that used to
  # be here: 6 was a reply to a reviewer, 8 was finishing the walkthrough
  # before that became the same act as finishing onboarding.
  enum :kind, {
    onboarding_completed: 0,   # finished onboarding, which ends with the walkthrough
    first_project_created: 1,  # started their first submission
    shipped: 2,                # shipped for review
    reshipped: 3,              # shipped again after a verdict
    approved: 4,               # a reviewer said yes
    devlogged: 5,              # a devlog was validated
    granted: 7,                # an admin decided this was worth something
    high_quality: 9            # a reviewer called the work good, not just done
  }, validate: true

  # kind => coins.
  COIN_VALUES = {
    "onboarding_completed" => 10,
    "first_project_created" => 10,
    "shipped" => 25,
    "reshipped" => 15,
    "approved" => 40,
    "devlogged" => 12,
    # The admin names the number on this one, so the table has none to give.
    "granted" => 0,
    # Paid in gems, and only in gems. Being good is not worth more hours.
    "high_quality" => 0
  }.freeze

  # kind => gems. Coins are paid for doing the act; a gem is paid for a
  # reviewer judging the act was good, so exactly one kind is in here and
  # everything else falls through the default of nothing.
  GEM_VALUES = {
    "high_quality" => 1
  }.freeze

  # Never deduplicated: an admin paying the same person twice is two decisions,
  # not one repeated request.
  REPEATABLE = %w[granted].freeze

  # Kinds written only so an internal quest has a timestamp to report. They pay
  # nothing and nobody is shown them, so they are kept off the coins page as
  # well as out of the noticeboard. Empty today: every internal quest so far
  # rides on an act that was already in the ledger. Anything added here needs a
  # `0` in COIN_VALUES and a grant site at the moment the act happens.
  INTERNAL_KINDS = [].freeze

  # Acts that mark a day as one somebody showed up for. `approved` and
  # `granted` are absent on purpose: those land on somebody else's clock, and
  # would keep a streak alive on a day the participant did nothing.
  # `high_quality` is out for the same reason `approved` is: the reviewer
  # chooses the day it lands on, not the participant.
  QUALIFYING = %w[onboarding_completed first_project_created shipped reshipped devlogged].freeze

  validates :coins, numericality: { greater_than_or_equal_to: 0, only_integer: true }
  # Same rule as coins: no row takes anything away.
  validates :gems, numericality: { greater_than_or_equal_to: 0, only_integer: true }
  # The participant is shown this sentence, and a number with no explanation
  # reads as a mistake or a favour.
  validates :reason, presence: true, if: :granted?
  validates :reason, length: { maximum: 500 }, allow_blank: true

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }
  # What a participant is shown of their own ledger.
  scope :readable, -> { where.not(kind: INTERNAL_KINDS) }
  scope :oldest_first, -> { order(:created_at, :id) }

  # Immutable once written. Correcting the record means adding to it.
  def readonly? = persisted?

  # --- Writing one -------------------------------------------------------

  # The only way an entry is created. Returns nil when this exact thing has
  # already been paid for, which is what makes every call site safe to run
  # twice: the check queries the same columns the unique index covers, and
  # when two writers pass the check at once the unique index settles it —
  # the loser's insert raises and is folded back into "already paid".
  def self.grant!(user:, kind:, source: nil, actor: nil, reason: nil, coins: nil, gems: nil,
                  once: nil)
    coins_for = COIN_VALUES.fetch(kind.to_s)
    gems_for = GEM_VALUES.fetch(kind.to_s, 0)
    once = !REPEATABLE.include?(kind.to_s) if once.nil?

    return nil if once && paid?(user: user, kind: kind, source: source)

    mark_the_day(user, kind)

    entry = begin
      create!(
        user: user, kind: kind, source: source, actor: actor, reason: reason,
        # A caller may name a larger number, never a negative one: the
        # validation refuses it, so no total can go down.
        coins: coins || coins_for,
        gems: gems || gems_for
      )
    rescue ActiveRecord::RecordNotUnique
      # Lost a race against a concurrent grant of the same act. The day was
      # already marked above; that is idempotent, so nothing to unwind.
      return nil
    end

    # After the row exists: badge conditions are questions about the ledger.
    Badges.refresh!(user)

    # The only kind that happens while the participant is not looking at a page
    # about it, so the only one that notifies from here.
    Notices.grant(entry) if entry.granted?

    entry
  end

  # Recounted here rather than in a job: this is already a write path, and the
  # rule is that a *render* never computes a streak.
  def self.mark_the_day(user, kind)
    return unless QUALIFYING.include?(kind.to_s)

    ActivityDay.record!(user: user, on: user.today, source: :act)
    Streaks::Recount.call(user)
  end
  private_class_method :mark_the_day

  def self.paid?(user:, kind:, source: nil)
    where(user: user, kind: kind, source_type: source&.class&.name, source_id: source&.id).exists?
  end

  # --- Reading them ------------------------------------------------------

  def self.coins_for(user) = where(user: user).sum(:coins)

  def self.gems_for(user) = where(user: user).sum(:gems)
end
