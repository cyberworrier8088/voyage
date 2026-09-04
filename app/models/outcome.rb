# frozen_string_literal: true

# Not stored: derived from the trail + ledger each render to determine
# whether this is somebody arriving at news. Shared by the ceremony and the
# status strip so they can't both fire for the same event.
class Outcome
  # `kinds`: ledger kinds this act pays. `tier`: how loudly it lands (0 for
  # rejection = no animation, but still gets the staged reveal).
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
      headline: "Rejected.",
      line: "A reviewer has asked for changes. This is a step in the process, not the end of it."
    }
  }.freeze

  # A reship gets its own marker rather than reusing "shipped".
  MARKERS = {
    "submitted" => %w[shipped reshipped],
    "approved" => %w[approved],
    "rejected" => %w[rejected reverted]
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

  # Keyed on the marker, not the status, so two rejections count as two
  # separate pieces of news.
  def key = "outcome-#{project.id}-#{marker.id}"

  def verdict_words = marker.body.presence

  # `ship!`/`decide!` write the trail entry then the payout in one
  # transaction, so a payout is never older than its own marker — this lets
  # a reship correctly find no payout of its own.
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

  # Compares current rank against what it would be without this payout,
  # rather than storing a before/after snapshot.
  def ranked_up? = paid? && Keep.rank_for(coins_total - coins) != rank

  # Badges.refresh! runs inside LedgerEntry.grant!, so anything earned by
  # this act is newer than its marker.
  def badges = @badges ||= user.badges.where(created_at: marker.created_at..).to_a

  def reveal? = ranked_up? || badges.any?

  def rung = @rung ||= Keep.rung_for(coins_total)

  # One-sentence version for the aria-live region, since screen readers
  # shouldn't have to wait through the full animation.
  def summary
    parts = [ "#{headline} #{line}" ]
    parts << "This earned #{coins} coins." if paid?
    parts << "You are #{rank} now." if ranked_up?
    parts << "New badge: #{badges.map(&:name).to_sentence}." if badges.any?
    parts.join(" ")
  end
end
