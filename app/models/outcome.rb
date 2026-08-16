# frozen_string_literal: true

# What just happened to a submission, and what it earned. Nothing here is
# stored: it reads the trail and the ledger and works out whether this render
# is somebody arriving at news. Kept out of the component so the ceremony and
# the status strip, which must not both throw a party, ask the same object.
class Outcome
  # `kinds` are the ledger kinds this act pays, `tier` how loudly it lands. Tier
  # 0 for a rejection is deliberate: no freeze, no shake, no chime. It still
  # gets the staged reveal, because what is revealed is that it counted.
  OCCASIONS = {
    "submitted" => {
      kinds: %w[shipped reshipped], tier: 2, glyph: "⚑", tone: :brass,
      headline: "Shipped.",
      line: "It is out of your hands and into the queue."
    },
    "approved" => {
      kinds: %w[approved], tier: 3, glyph: "✔", tone: :verdant,
      headline: "Approved.",
      line: "A reviewer read the whole thing and signed it off."
    },
    "rejected" => {
      kinds: [], tier: 0, glyph: "↺", tone: :ember,
      headline: "Sent back.",
      line: "A reviewer has asked for changes. This is a step in the process, not the end of it."
    }
  }.freeze

  # A reship is its own marker, so the fourth ship is its own moment.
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

  # Keyed on the entry and not the status: two rejections are two pieces of
  # news, and keying on "rejected" would make the second one furniture.
  def key = "outcome-#{project.id}-#{marker.id}"

  # First on the page, above anything this act earned: somebody whose work came
  # back should not scroll past a coin count to reach it.
  def verdict_words = marker.body.presence

  # `created_at` is the whole check: `ship!` and `decide!` write the trail entry
  # and then the payout in one transaction, so this act's payout is never older
  # than its marker. A reship finds only the first one's payout and correctly
  # reports that this time there was nothing.
  def payout
    return @payout if defined?(@payout)

    found = LedgerEntry.where(user: user, source: project, kind: @occasion[:kinds]).last
    @payout = found && found.created_at >= marker.created_at ? found : nil
  end

  def coins = payout&.coins.to_i

  def paid? = coins.positive?

  # --- What it revealed ----------------------------------------------------

  def coins_total = @coins_total ||= user.coins

  def rank = Keep.rank_for(coins_total)

  # What the rank would have been without what this act paid, rather than a
  # stored before-and-after.
  def ranked_up? = paid? && Keep.rank_for(coins_total - coins) != rank

  # `Badges.refresh!` runs inside `LedgerEntry.grant!`, so anything earned by this
  # act is newer than its marker.
  def badges = @badges ||= user.badges.where(created_at: marker.created_at..).to_a

  def reveal? = ranked_up? || badges.any?

  # --- The coin meter ------------------------------------------------------
  #
  # Measured across the current rung exactly as StandingComponent does it, so
  # this bar and the one on the coins page agree.

  def next_rank = @next_rank ||= Keep.next_rank_for(coins_total)

  def rung_floor
    Keep::RANKS.reverse_each.find { |threshold, _| coins_total >= threshold }&.first || 0
  end

  def rung_span = next_rank ? next_rank.first - rung_floor : 1

  def rung_progress = next_rank ? coins_total - rung_floor : 1

  def to_go = next_rank ? next_rank.first - coins_total : 0

  # The whole outcome in one sentence, for the live region: nobody should have
  # to sit through a five-beat animation to be told what happened.
  def summary
    parts = [ "#{headline} #{line}" ]
    parts << "This earned #{coins} coins." if paid?
    parts << "You are #{rank} now." if ranked_up?
    parts << "New badge: #{badges.map(&:name).to_sentence}." if badges.any?
    parts.join(" ")
  end
end
