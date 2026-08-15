# frozen_string_literal: true

# What just happened to a submission, and what it earned.
#
# Not an Active Record model — nothing here is stored. It reads the trail and
# the ledger that are already written and works out whether the page being
# rendered is somebody arriving at news, which is the only question the
# ceremony needs answered. Kept out of the component so that the decision
# "there is a moment here" is testable on its own, and so the two places that
# need to know — the ceremony and the status strip, which must not both throw a
# party — ask the same object.
#
# The three occasions and nothing else. A draft has no ceremony because nobody
# has seen it; an edit has no ceremony because editing is not an event in
# somebody's program, it is Tuesday.
class Ceremony
  # `award` is the ledger kind this act pays, `tier` how loudly it lands.
  #
  # Tier 0 for a rejection is the whole design of that path: no freeze, no
  # shake, no chime. A rejection is a step and not an error, and a screen that
  # detonates when your work comes back is a screen that reads as a punishment.
  # It still gets the full staged reveal, because the thing being revealed is
  # that the coming back already counted for something.
  OCCASIONS = {
    "submitted" => {
      award: "shipped", tier: 2, glyph: "⚑", tone: :brass,
      headline: "Shipped.",
      line: "It is out of your hands and into the queue."
    },
    "approved" => {
      award: "approved", tier: 3, glyph: "✔", tone: :verdant,
      headline: "Approved.",
      line: "A reviewer read the whole thing and signed it off."
    },
    "rejected" => {
      award: "revised", tier: 0, glyph: "↺", tone: :ember,
      headline: "Sent back.",
      line: "A reviewer has asked for changes. This is a step in the process, not the end of it."
    }
  }.freeze

  # Which trail entry marks the occasion. A reship is its own entry, which is
  # what lets the fourth hand-in of the same submission be its own moment
  # rather than a repeat of the first.
  MARKERS = {
    "submitted" => %w[shipped reshipped],
    "approved" => %w[approved],
    "rejected" => %w[rejected]
  }.freeze

  def self.for(project)
    occasion = OCCASIONS[project.status]
    return nil if occasion.nil?

    marker = project.events.shared.where(kind: MARKERS.fetch(project.status)).last
    return nil if marker.nil?

    new(project, occasion, marker)
  end

  attr_reader :project, :marker

  def initialize(project, occasion, marker)
    @project = project
    @occasion = occasion
    @marker = marker
  end

  def tier = @occasion[:tier]
  def glyph = @occasion[:glyph]
  def tone = @occasion[:tone]
  def headline = @occasion[:headline]
  def line = @occasion[:line]

  def user = project.user

  # Once per tab, keyed on the *entry* and not on the status: two rejections of
  # the same submission are two pieces of news, and keying on "rejected" would
  # make the second one furniture the moment it arrived.
  def key = "ceremony-#{project.id}-#{marker.id}"

  # What the reviewer actually wrote. First on the page, above anything this
  # act earned: somebody whose work came back is here to read that and nothing
  # else, and making them scroll past a coin count to reach it would be the
  # single most tone-deaf thing on the site.
  def verdict_words = marker.body.presence

  # The ledger row this act paid, or nil.
  #
  # `created_at` is the whole check. Both `ship!` and `decide!` write the trail
  # entry and then the award inside one transaction, so an award belonging to
  # this act is never older than the entry marking it. A reship, or a second
  # rejection, finds only the award the *first* one paid and correctly reports
  # that this time there was nothing — those acts pay once and saying otherwise
  # would be inventing a number.
  def award
    return @award if defined?(@award)

    found = Award.find_by(user: user, source: project, kind: @occasion[:award])
    @award = found && found.created_at >= marker.created_at ? found : nil
  end

  def coins = award&.coins.to_i

  def ability = award&.ability.presence

  def ability_name = ability && Onboarding::ABILITIES.find { |key, _| key.to_s == ability }&.at(1)

  def paid? = coins.positive? || ability.present?

  # --- What it revealed ----------------------------------------------------

  def coins_total = @coins_total ||= user.coins

  def rank = Keep.rank_for(coins_total)

  # Good faith rather than a stored before-and-after: this asks what the rank
  # would have been without what this act paid. Nothing else is usually moving
  # in the same second, and the sentence it produces — "you are a Knight now" —
  # is either true or absent.
  def ranked_up? = paid? && Keep.rank_for(coins_total - coins) != rank

  # Badges are written by `Badges.refresh!` from inside `Award.grant!`, so
  # anything earned by this act is newer than the entry marking it.
  def badges = @badges ||= user.badges.where(created_at: marker.created_at..).to_a

  def reveal? = ranked_up? || badges.any?

  # --- The coin meter ------------------------------------------------------
  #
  # Across the current rung, the same way StandingComponent measures it, so the
  # bar that fills here and the bar on the Skills page are the same bar at the
  # same position. Two different pictures of one number is how somebody stops
  # trusting either.

  def next_rank = @next_rank ||= Keep.next_rank_for(coins_total)

  def rung_floor
    Keep::RANKS.reverse_each.find { |threshold, _| coins_total >= threshold }&.first || 0
  end

  def rung_span = next_rank ? next_rank.first - rung_floor : 1

  def rung_progress = next_rank ? coins_total - rung_floor : 1

  def to_go = next_rank ? next_rank.first - coins_total : 0

  # One sentence carrying the whole outcome, for the live region. Everything
  # the staged reveal shows in five beats, said once and in order, because the
  # reveal is a visual arrangement and nobody should have to sit through an
  # arrangement to be told what happened.
  def summary
    parts = [ "#{headline} #{line}" ]
    parts << "This earned #{coins} coins and a point of #{ability_name}." if paid? && ability_name
    parts << "You are #{rank} now." if ranked_up?
    parts << "New badge: #{badges.map(&:name).to_sentence}." if badges.any?
    parts.join(" ")
  end
end
