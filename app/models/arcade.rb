# frozen_string_literal: true

# The Fairgrounds games. Each verifier responds to `verify(result)` and returns the result to save,
# possibly with a corrected score or won flag, or nil to refuse the run. `shells` turns a verified
# result's score into silver shells, before ShellEntry::WEEKLY_CAP.
module Arcade
  Result = Data.define(:game, :variant, :seed, :moves, :score, :won, :duration_ms)

  LIGHTS_SHELLS = { "small" => 4, "large" => 8 }.freeze

  GAMES = {
    # Every saved Harbor Lights run is solved. Each tap over the board's par costs a shell, down to 1.
    "lights" => { better: :lower, variants: %w[small large], verifier: Lights.new,
                  shells: ->(result) {
                    most = LIGHTS_SHELLS.fetch(result.variant)
                    over_par = result.score - Lights.start(result.seed, result.variant).par
                    (most - over_par).clamp(1, most)
                  } },
    "tide" => { better: :higher, variants: [], verifier: Tide, shells: ->(result) { result.score / 100 } },
    "crates" => { better: :higher, variants: [], verifier: Crates, shells: ->(result) { result.score / 2 } },
    "market" => { better: :higher, variants: [], verifier: Market, shells: ->(result) { result.score / 250 } }
  }.freeze

  def self.game(key) = GAMES[key.to_s]

  def self.shells_for(result) = GAMES.fetch(result.game)[:shells].call(result)

  def self.variant?(key, variant)
    variants = GAMES.fetch(key)[:variants]
    variants.empty? ? variant.nil? : variants.include?(variant)
  end

  def self.keys_where(better) = GAMES.select { |_, game| game[:better] == better }.keys
end
