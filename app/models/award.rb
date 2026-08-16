# frozen_string_literal: true

# One thing somebody earned. Appended, never altered. Three rules the rest of
# the progression layer is built on:
#
#   Standing only goes up. There is no negative award; a mistake is corrected
#   by a new row explaining it. Everything downstream assumes a monotonic total.
#
#   Effort is paid, not only outcome. `revised` is granted when a rejection is
#   recorded, so the page carrying the bad news carries something earned.
#
#   Nothing is driven by tracked seconds. Paying for hours would turn the
#   evidence a reviewer judges on into currency.
class Award < ApplicationRecord
  belongs_to :user
  belongs_to :source, polymorphic: true, optional: true
  belongs_to :actor, class_name: "User", optional: true

  enum :kind, {
    enlisted: 0,     # finished onboarding
    drafted: 1,      # first submission started
    shipped: 2,      # shipped for review
    revised: 3,      # sent back, and credited for the work already done
    approved: 4,     # a reviewer said yes
    devlogged: 5,    # a devlog was validated
    answered: 6,     # replied to a reviewer
    granted: 7,      # an admin decided this was worth something
    toured: 8        # took the walk round the app
  }, validate: true

  # kind => coins.
  ACTS = {
    "enlisted" => 10,
    "drafted" => 10,
    "shipped" => 25,
    "revised" => 15,
    "approved" => 40,
    "devlogged" => 12,
    "answered" => 8,
    "toured" => 10,
    # The admin names the number on this one, so the table has none to give.
    "granted" => 0
  }.freeze

  # Never deduplicated: an admin paying the same person twice is two decisions,
  # not one repeated request.
  REPEATABLE = %w[granted].freeze

  # Acts that mark a day as one somebody showed up for. `approved`, `revised`
  # and `granted` are absent on purpose: those land on somebody else's clock,
  # and would keep a streak alive on a day the participant did nothing.
  QUALIFYING = %w[enlisted drafted shipped devlogged answered].freeze

  validates :coins, numericality: { greater_than_or_equal_to: 0, only_integer: true }
  # The participant is shown this sentence, and a number with no explanation
  # reads as a mistake or a favour.
  validates :reason, presence: true, if: :granted?
  validates :reason, length: { maximum: 500 }, allow_blank: true

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }
  scope :oldest_first, -> { order(:created_at, :id) }

  # Immutable once written. Correcting the record means adding to it.
  def readonly? = persisted?

  # --- Writing one -------------------------------------------------------

  # The only way an award is created. Returns nil when this exact thing has
  # already been paid for, which is what makes every call site safe to run
  # twice: the check queries the same columns the unique index covers, so
  # nothing has to remember to set a flag.
  def self.grant!(user:, kind:, source: nil, actor: nil, reason: nil, coins: nil, once: nil)
    coins_for = ACTS.fetch(kind.to_s)
    once = !REPEATABLE.include?(kind.to_s) if once.nil?

    return nil if once && paid?(user: user, kind: kind, source: source)

    mark_the_day(user, kind)

    award = create!(
      user: user, kind: kind, source: source, actor: actor, reason: reason,
      # A caller may name a larger number, never a negative one: the
      # validation refuses it, so no total can go down.
      coins: coins || coins_for
    )

    # After the row exists: badge conditions are questions about the ledger.
    Badges.refresh!(user)

    # The only kind that happens while the participant is not looking at a page
    # about it, so the only one that notifies from here.
    Notices.grant(award) if award.granted?

    award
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
end
