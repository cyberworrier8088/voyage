# frozen_string_literal: true

class Outcome
  OCCASIONS = {
    "submitted" => {
      kinds: %w[shipped reshipped], tier: 2, glyph: "⚑", tone: :gold,
      headline: "Shipped.",
      line: "It is out of your hands and into the queue."
    },
    "approved" => {
      kinds: %w[approved], tier: 3, glyph: "✔", tone: :green,
      headline: "Approved.",
      line: "A reviewer read the whole thing and signed it off."
    },
    "rejected" => {
      kinds: [], tier: 0, glyph: "↺", tone: :red,
      headline: "Rejected.",
      line: "A reviewer has asked for changes. This is a step in the process, not the end of it."
    }
  }.freeze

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

  def key = "outcome-#{project.id}-#{marker.id}"

  def verdict_words = marker.body.presence

  # ship!/decide! write the trail entry then the payout in one transaction, so a reship correctly finds no payout of its own.
  def payout
    return @payout if defined?(@payout)

    found = LedgerEntry.where(user: user, source: project, kind: @occasion[:kinds]).last
    @payout = found && found.created_at >= marker.created_at ? found : nil
  end

  def coins = payout&.coins.to_i

  def paid? = coins.positive?

  def coins_total = @coins_total ||= user.coins

  def rank = Keep.rank_for(coins_total)

  def ranked_up? = paid? && Keep.rank_for(coins_total - coins) != rank

  def badges = @badges ||= user.badges.where(created_at: marker.created_at..).to_a

  def reveal? = ranked_up? || badges.any?

  def rung = @rung ||= Keep.rung_for(coins_total)

  def summary
    parts = [ "#{headline} #{line}" ]
    parts << "This earned #{coins} coins." if paid?
    parts << "You are #{rank} now." if ranked_up?
    parts << "New badge: #{badges.map(&:name).to_sentence}." if badges.any?
    parts.join(" ")
  end
end
