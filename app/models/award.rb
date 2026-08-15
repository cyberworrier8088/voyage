# frozen_string_literal: true

# One thing somebody earned. Appended, never altered.
#
# The rules that make the rest of the progression layer safe all live here:
#
#   Standing only goes up. There is no negative award, and a mistake is
#   corrected by explaining it in a new row rather than by taking a number
#   back. Everything downstream (the celebration, the rank, the badge) is
#   built on a total being monotonic, and a total that can drop is one that
#   cannot safely be celebrated at all.
#
#   Effort is paid, not only outcome. `revised` exists so that being sent back
#   is a step forward with something to show for it rather than the moment
#   somebody leaves. It is granted when the rejection is recorded, so it is
#   already on the page that carries the bad news.
#
#   Nothing here is driven by tracked seconds. Hours are the evidence a
#   reviewer judges a submission on; paying for them would turn that evidence
#   into currency and would pay the slow participant more than the fast one for
#   the same finished work.
class Award < ApplicationRecord
  belongs_to :user
  belongs_to :source, polymorphic: true, optional: true
  belongs_to :actor, class_name: "User", optional: true

  # What was done. The ability each one feeds is in ACTS below, not here, so
  # the mapping can be read as a single table rather than reconstructed from a
  # scattering of constants.
  enum :kind, {
    enlisted: 0,     # finished the way in
    drafted: 1,      # first submission started
    shipped: 2,      # handed in
    revised: 3,      # sent back, and credited for the work already done
    approved: 4,     # a reviewer said yes
    devlogged: 5,    # a devlog was validated
    answered: 6,     # replied to a reviewer
    granted: 7       # an admin decided this was worth something
  }, validate: true

  # kind => [coins, ability]
  #
  # The ability each act feeds is meant to be guessable without being told:
  # shipping is might, revising is craft, talking to a reviewer or writing a
  # devlog is wits, and coming back after a rejection, or being handed
  # something for helping, is spirit. A participant who cannot work out why a
  # number moved has been given a number, not a reward.
  ACTS = {
    "enlisted" => [ 10, :spirit ],
    "drafted" => [ 10, :wits ],
    "shipped" => [ 25, :might ],
    "revised" => [ 15, :craft ],
    "approved" => [ 40, :might ],
    "devlogged" => [ 12, :wits ],
    "answered" => [ 8, :wits ],
    # Coins the admin names, and no ability at all. An admin grant is for the
    # things the program cannot see, like helping somebody in a thread or
    # running an event, and there is no honest way to decide which of the four that was.
    # A guess here would put a number on a sheet that the participant cannot
    # trace back to anything they did.
    "granted" => [ 0, nil ]
  }.freeze

  # The one kind that is never deduplicated: an admin handing out the same
  # amount to the same person twice is two decisions, not one repeated request,
  # and the second must not be silently swallowed.
  REPEATABLE = %w[granted].freeze

  # Acts the participant performed themselves, which therefore mark the day as
  # one they showed up for. Shipping from a phone must not break a run, and
  # neither must a day spent writing rather than coding.
  #
  # `approved` and `revised` are absent on purpose: those land on the
  # *reviewer's* clock, and crediting somebody a day for being reviewed would
  # keep a streak alive on a day they did nothing. `granted` too: an admin
  # deciding you deserved something is not you turning up.
  QUALIFYING = %w[enlisted drafted shipped devlogged answered].freeze

  ABILITIES = Onboarding::ABILITY_KEYS.map(&:to_s).freeze

  validates :coins, numericality: { greater_than_or_equal_to: 0, only_integer: true }
  validates :ability_points, numericality: { greater_than_or_equal_to: 0, only_integer: true }
  validates :ability, inclusion: { in: ABILITIES }, allow_nil: true
  # An admin handing out a number without saying why is the one case where the
  # reason is the substance rather than a note about it: the participant is
  # shown this sentence, and "someone decided you deserved 50 coins" with no
  # further explanation reads as a mistake or a favour.
  validates :reason, presence: true, if: :granted?
  validates :reason, length: { maximum: 500 }, allow_blank: true

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }
  scope :oldest_first, -> { order(:created_at, :id) }

  # Immutable once written, exactly like ProjectEvent. Correcting the record
  # means adding to it.
  def readonly? = persisted?

  # --- Writing one -------------------------------------------------------

  # The only way an award is created. Returns the row, or nil when this exact
  # thing has already been paid for.
  #
  # `once:` is what makes every call site safe to run twice. A ship that is
  # retried, a page that is refreshed and a background job that runs again all
  # arrive here, and the check is a query against the same columns the unique
  # index covers rather than a flag on the source, so nothing has to remember
  # to set one.
  def self.grant!(user:, kind:, source: nil, actor: nil, reason: nil, coins: nil, once: nil)
    coins_for, ability = ACTS.fetch(kind.to_s)
    once = !REPEATABLE.include?(kind.to_s) if once.nil?

    return nil if once && paid?(user: user, kind: kind, source: source)

    mark_the_day(user, kind)

    award = create!(
      user: user, kind: kind, source: source, actor: actor, reason: reason,
      # Only ever added. A caller may name a larger number than the table's,
      # never a negative one. The validation refuses it, so there is no path
      # by which a total goes down.
      coins: coins || coins_for,
      ability: ability&.to_s,
      # One point per award, always. The interesting number is how many times
      # you did the thing, and a variable ability gain would make the sheet a
      # second standing track rather than a record of what you actually do.
      ability_points: ability ? 1 : 0
    )

    # After the row exists, not before: every condition in the catalogue is a
    # question about the ledger, and asking it a moment early answers about the
    # world without this award in it.
    Badges.refresh!(user)

    # An admin grant is the one kind with no page of its own that the
    # participant was already looking at when it happened. Every other kind is
    # something they just did, or something a review path is already DMing
    # about, so this is the only one that notifies from here.
    Notices.grant(award) if award.granted?

    award
  end

  # An act qualifies the day it happened on, and moves the streak with it.
  #
  # Recounting here rather than in a job because this is a write path (a ship,
  # a devlog, a reply) and the rule the streak has to keep is that a *render*
  # never computes it. It is a handful of queries against one indexed column,
  # on a request that was already writing.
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

  # The four totals, as a hash, including the ones nobody has fed yet. A sheet
  # missing three of its four rows because they happen to be zero is a broken
  # sheet, not an empty one.
  def self.ability_points_for(user)
    counted = where(user: user).where.not(ability: nil).group(:ability).sum(:ability_points)
    ABILITIES.index_with { |ability| counted[ability].to_i }
  end
end
