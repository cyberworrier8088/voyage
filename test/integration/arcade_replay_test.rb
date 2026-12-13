# frozen_string_literal: true

require "test_helper"

# The fixtures in test/fixtures/files/arcade/{crates,tide}.json were played through arcade/crates.js and
# arcade/tide.js. Ways a run could be misjudged: the Ruby engine deals, drops, traces or pops differently from
# the browser, the client's score or won flag is trusted, a Crate Hold run's ticks run backwards or ahead
# of the time played, a Tide Pop shot is aimed outside the shooter's range, a shot after the run ended or a
# run not played out is accepted, or a malformed move is accepted.
class ArcadeReplayTest < ActionDispatch::IntegrationTest
  BODIES = Rails.root.join("tmp/screenshots/arcade")
  FIXTURES = %w[crates tide].index_with do |game|
    JSON.parse(Rails.root.join("test/fixtures/files/arcade/#{game}.json").read)["runs"].index_by { it["name"] }
  end

  setup { Flipper.enable(:fairgrounds) }
  teardown { Flipper.disable(:fairgrounds) }

  setup do
    @player = create_user(username: "player")
    sign_in_as(@player)
    FileUtils.mkdir_p(BODIES)
  end

  test "the server replays each fixture run and saves its own score" do
    FIXTURES.each do |game, runs|
      runs.each_value do |run|
        finish(game, run, moves: run["moves"], score: 99_999, won: !run["won"])
        assert_response :success, "#{game} #{run["name"]}"
        assert_equal [ run["score"], run["won"] || false ], response.parsed_body.values_at("score", "won"), "#{game} #{run["name"]}"
        File.write(BODIES.join("#{game}-#{run["name"]}.json"), response.body)
      end
    end

    expected = FIXTURES.flat_map { |game, runs| runs.values.map { [ game, it["score"], it["moves"].size ] } }
    assert_equal expected, @player.arcade_runs.order(:id).map { [ it.game, it.score, it.moves ] }
  end

  test "a Crate Hold run places the fixture's pieces" do
    FIXTURES["crates"].each_value do |run|
      game = Arcade::Crates.new(run["seed"])
      run["moves"].each { |tick, key| game.apply(tick, key) }
      game.play_out
      assert_equal [ run["score"], run["placed"] ], [ game.rows, game.placed ], run["name"]
    end
  end

  test "a Crate Hold run with ticks out of order, ahead of the clock, or a malformed move is not saved" do
    run = FIXTURES["crates"].fetch("cleared")
    moves = run["moves"]
    {
      "ticks out of order" => [ moves[1], moves[0], *moves.drop(2) ],
      "negative tick" => [ [ -1, "left" ], *moves ],
      "ahead of the clock" => [ *moves, [ 1_000_000, "drop" ] ],
      "unknown key" => [ [ 0, "hold" ], *moves ],
      "malformed" => [ 3, *moves ]
    }.each do |label, bad|
      finish("crates", run, moves: bad, score: 1, won: false)
      assert_response :unprocessable_content, label
    end
    assert_empty @player.arcade_runs
  end

  test "a Tide Pop run with an out-of-range angle, a shot after the end, or one not played out is not saved" do
    run = FIXTURES["tide"].fetch("loss")
    moves = run["moves"]
    {
      "too low" => [ Arcade::Tide::MIN_ANGLE - 1, *moves ],
      "too high" => [ Arcade::Tide::MAX_ANGLE + 1, *moves ],
      "fractional" => [ 900.5, *moves ],
      "after the end" => [ *moves, 900 ],
      "not over" => moves[0...-1]
    }.each do |label, bad|
      finish("tide", run, moves: bad, score: 1, won: false)
      assert_response :unprocessable_content, label
    end
    assert_empty @player.arcade_runs
  end

  private

  def finish(game, run, moves:, score:, won:)
    original = Arcade::Rng.method(:new_seed)
    begin
      Arcade::Rng.define_singleton_method(:new_seed) { run["seed"] }
      post arcade_start_path, params: { game: game }, as: :json
    ensure
      Arcade::Rng.define_singleton_method(:new_seed, original)
    end
    travel(1.minute) do
      post arcade_finish_path, params: { token: response.parsed_body["token"], moves: moves, score: score, won: won }, as: :json
    end
  end
end
