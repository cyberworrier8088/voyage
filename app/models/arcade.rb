# frozen_string_literal: true

# The Fairgrounds games. Each engine responds to:
#   opening(draws, variant)          the game as it starts, taking its draws from an Arcade::Draws
#   play(game, moves, tick: nil)     the game after the moves, or nil when a move is refused
#   finish(game, moves)              [score, won] once the game is over, or nil; Harbor Lights adds the
#                                    outcome, "lit" or "dark", and Tide Pop the bubbles cleared
# `steps` games send each move to the server as it's played (ArcadePlay#step!), so the browser only gets
# draws already made. `shells` turns a finished run's score into silver shells, before the caps in ShellEntry.
# `target` is the ArcadeRun column a campaign step's target is compared with. `beatable` games can be won.
module Arcade
  LIGHTS_SHELLS = { "small" => 4, "large" => 8 }.freeze

  GAMES = {
    # Every saved Harbor Lights run is finished. Each tap over the par of the outcome it reached costs a
    # shell, down to 1.
    "lights" => { better: :lower, variants: %w[small large], engine: Lights, steps: false,
                  min_move_ms: Lights::MIN_MOVE_MS, beatable: true, target: :score,
                  shells: ->(score, board, variant) {
                    most = LIGHTS_SHELLS.fetch(variant)
                    (most - (score - board.outcome_par)).clamp(1, most)
                  } },
    "tide" => { better: :higher, variants: [], engine: Tide, steps: true, min_move_ms: Tide::MIN_MOVE_MS,
                beatable: true, target: :cleared,
                shells: ->(score, *) { score / 100 } },
    "crates" => { better: :higher, variants: [], engine: Crates, steps: true, min_move_ms: Crates::MIN_MOVE_MS,
                  tick_ms: Crates::TICK_MS, beatable: false, target: :score, shells: ->(score, *) { score / 2 } },
    "market" => { better: :higher, variants: [], engine: Market, steps: true, min_move_ms: Market::MIN_MOVE_MS,
                  beatable: false, target: :score,
                  shells: ->(score, *) { score / 250 } }
  }.freeze

  def self.game(key) = GAMES[key.to_s]

  # Where a run's draws come from once its `recorded` draws are used up. Tests swap in a seeded
  # generator, so fixed moves replay the same way.
  def self.fresh_draws(_recorded) = Draws::Secure

  def self.variant?(key, variant)
    variants = GAMES.fetch(key)[:variants]
    variants.empty? ? variant.nil? : variants.include?(variant)
  end

  def self.beatable_keys = GAMES.select { |_, game| game[:beatable] }.keys

  def self.beaten?(run) = run.won && GAMES.fetch(run.game)[:beatable]

  def self.reached?(run, target)
    spec = GAMES.fetch(run.game)
    value = run.public_send(spec[:target])
    spec[:better] == :lower ? value <= target : value >= target
  end

  def self.keys_where(better) = GAMES.select { |_, game| game[:better] == better }.keys
end
