# frozen_string_literal: true

# The Playhouse Cay games. Each verifier responds to `verify(result)` and returns the result to save,
# possibly with a corrected score or won flag, or nil to refuse the run.
module Arcade
  Result = Data.define(:game, :variant, :seed, :moves, :score, :won, :duration_ms)

  GAMES = {
    "lights" => { better: :lower, variants: %w[small large], verifier: Plausible.new(min_move_ms: 150, min_score_per_move: 1, max_score_per_move: 1) },
    "tide" => { better: :higher, variants: [], verifier: Plausible.new(min_move_ms: 400, max_score_per_move: 2_000) },
    "crates" => { better: :higher, variants: [], verifier: Plausible.new(min_move_ms: 50, max_score_per_move: 4) },
    "market" => { better: :higher, variants: [], verifier: Plausible.new(min_move_ms: 300, max_score_per_move: 5_000) }
  }.freeze

  def self.game(key) = GAMES[key.to_s]

  def self.variant?(key, variant)
    variants = GAMES.fetch(key)[:variants]
    variants.empty? ? variant.nil? : variants.include?(variant)
  end

  def self.keys_where(better) = GAMES.select { |_, game| game[:better] == better }.keys
end
