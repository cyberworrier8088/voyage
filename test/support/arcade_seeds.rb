# frozen_string_literal: true

# Fixed arcade runs (test/fixtures/files/arcade) were recorded from a Park-Miller seed. Seeding the arcade
# makes the server draw that sequence, so the recorded moves replay to the recorded score.
module ArcadeSeeds
  class Rng
    MODULUS = 2_147_483_647

    def initialize(seed) = @state = seed

    def below(limit) = ((((@state = @state * 16_807 % MODULUS) - 1) / (MODULUS - 1).to_f) * limit).floor

    def skip(count) = tap { count.times { @state = @state * 16_807 % MODULUS } }
  end

  def seed_arcade(seed)
    @arcade_fresh_draws ||= Arcade.method(:fresh_draws)
    Arcade.define_singleton_method(:fresh_draws) { |recorded| Rng.new(seed).skip(recorded) }
  end

  def unseed_arcade
    Arcade.define_singleton_method(:fresh_draws, @arcade_fresh_draws) if @arcade_fresh_draws
  end

  def seeding_arcade(seed)
    seed_arcade(seed)
    yield
  ensure
    unseed_arcade
  end

  # Starts a run, lets `played` pass, then sends the moves one step at a time as the browser does.
  # Crate Hold sends them in one step that lets the pieces fall until the stack reaches the top.
  # Returns the run id, with the last step's response in `response`.
  def play_arcade(game, moves, seed:, variant: nil, played: 10.minutes)
    seeding_arcade(seed) do
      post arcade_start_path, params: { game: game, variant: variant }.compact, as: :json
      run_id = response.parsed_body["run_id"]
      travel played
      if game == "crates"
        step_arcade(run_id, 1, moves, ticks_to_play_out(moves, seed)) if moves.any?
      elsif Arcade::GAMES.fetch(game)[:steps]
        moves.each.with_index(1) { |move, index| step_arcade(run_id, index, [ move ]) }
      end
      run_id
    end
  end

  def step_arcade(run_id, index, moves, tick = nil)
    post arcade_step_path, params: { run_id: run_id, index: index, moves: moves, tick: tick }, as: :json
  end

  def finish_arcade(run_id, moves, score: 0, won: false)
    post arcade_finish_path, params: { run_id: run_id, moves: moves, score: score, won: won }, as: :json
  end

  # A recorded move can come after the stack reached the top, where the engine ignores it.
  def ticks_to_play_out(moves, seed)
    game = Arcade::Crates.play(Arcade::Crates.new(Rng.new(seed)), moves)
    game.play_out
    [ game.tick, moves.last[0] ].max
  end
end
