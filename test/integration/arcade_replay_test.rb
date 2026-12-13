# frozen_string_literal: true

require "test_helper"
require_relative "../support/arcade_seeds"

# The fixtures in test/fixtures/files/arcade/{crates,tide}.json were played through arcade/crates.js and
# arcade/tide.js. Ways a run could be misjudged: the Ruby engine deals, drops, traces or pops differently from
# the browser, the client's score or won flag is trusted, a Crate Hold step's ticks run backwards or ahead
# of the time played, a Tide Pop shot is aimed outside the shooter's range, a shot after the run ended or a
# run not played out is accepted, or a malformed move is accepted.
class ArcadeReplayTest < ActionDispatch::IntegrationTest
  include ArcadeSeeds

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
        run_id = play_arcade(game, run["moves"], seed: run["seed"])
        assert_response :success, "#{game} #{run["name"]}"
        finish_arcade(run_id, run["moves"], score: 99_999, won: !run["won"])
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
      game = Arcade::Crates.play(Arcade::Crates.new(ArcadeSeeds::Rng.new(run["seed"])), run["moves"])
      game.play_out
      assert_equal [ run["score"], run["placed"] ], [ game.rows, game.placed ], run["name"]
    end
  end

  test "a Crate Hold step with ticks out of order, ahead of the clock, or a malformed move is refused" do
    run = FIXTURES["crates"].fetch("cleared")
    moves = run["moves"]
    {
      "ticks out of order" => [ [ moves[1], moves[0], *moves.drop(2) ], moves.last[0] ],
      "negative tick" => [ [ [ -1, "left" ], *moves ], moves.last[0] ],
      "ahead of the clock" => [ moves, 1_000_000 ],
      "before the last move" => [ moves, moves.last[0] - 1 ],
      "no tick" => [ moves, nil ],
      "unknown key" => [ [ [ 0, "hold" ], *moves ], moves.last[0] ],
      "malformed" => [ [ 3, *moves ], moves.last[0] ]
    }.each do |label, (bad, tick)|
      run_id = play_arcade("crates", [], seed: run["seed"], played: 0.seconds)
      travel 10.minutes
      step_arcade(run_id, 1, bad, tick)
      assert_response :unprocessable_content, label
      assert_empty ArcadePlay.find_by(run_id: run_id).moves, label
    end
  end

  test "a Tide Pop shot out of range, after the end, or a run not played out is refused" do
    run = FIXTURES["tide"].fetch("loss")
    moves = run["moves"]
    [ Arcade::Tide::MIN_ANGLE - 1, Arcade::Tide::MAX_ANGLE + 1, 900.5, "900", [ 900 ] ].each do |angle|
      run_id = play_arcade("tide", [], seed: run["seed"])
      step_arcade(run_id, 1, [ angle ])
      assert_response :unprocessable_content, angle.inspect
    end

    run_id = play_arcade("tide", moves, seed: run["seed"])
    step_arcade(run_id, moves.size + 1, [ 900 ])
    assert_response :unprocessable_content, "after the end"

    run_id = play_arcade("tide", moves[0...-1], seed: run["seed"])
    finish_arcade(run_id, moves[0...-1])
    assert_response :unprocessable_content, "not over"
    assert_empty @player.arcade_runs
  end
end
