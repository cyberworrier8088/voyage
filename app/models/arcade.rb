# frozen_string_literal: true

# The Fairgrounds games. Each verifier responds to `verify(result)` and returns the result to save,
# possibly with a corrected score or won flag, or nil to refuse the run. `shells` is the silver shell
# reward for a saved run, before ShellEntry::WEEKLY_CAP.
module Arcade
  Result = Data.define(:game, :variant, :seed, :moves, :score, :won, :duration_ms)

  GAMES = {
    "lights" => { better: :lower, variants: %w[small large], verifier: Lights.new,
                  shells: ->(run) { run.won ? (run.variant == "large" ? 5 : 3) : 0 } },
    "tide" => { better: :higher, variants: [], verifier: Tide,
                shells: ->(run) { run.won ? 5 : (run.score >= 300 ? 2 : 0) } },
    "crates" => { better: :higher, variants: [], verifier: Crates, shells: ->(run) { [ run.score / 2, 5 ].min } },
    "market" => { better: :higher, variants: [], verifier: Market, shells: ->(run) { run.won ? 5 : 0 } }
  }.freeze

  def self.game(key) = GAMES[key.to_s]

  def self.shells_for(run) = GAMES.fetch(run.game)[:shells].call(run)

  def self.variant?(key, variant)
    variants = GAMES.fetch(key)[:variants]
    variants.empty? ? variant.nil? : variants.include?(variant)
  end

  def self.keys_where(better) = GAMES.select { |_, game| game[:better] == better }.keys
end
