# frozen_string_literal: true

require "test_helper"
require_relative "../support/arcade_seeds"

# test/fixtures/files/arcade/market.json is played through arcade/market.js by test/system/arcade_market_test.rb,
# so the two engines agree when both pass. Ways a run could be misjudged: the deal, refill or reshuffle draws
# in a different order, cascades score or clear differently, a stall doesn't open the next one, the client's
# score is trusted, or a swap that matches nothing, a swap between tiles that aren't neighbours, a move after
# the last one, an unfinished run or a malformed move is accepted.
class ArcadeMarketTest < ActionDispatch::IntegrationTest
  include ArcadeSeeds

  BODIES = Rails.root.join("tmp/screenshots/arcade")
  RUNS = JSON.parse(Rails.root.join("test/fixtures/files/arcade/market.json").read)["runs"].index_by { it["name"] }

  setup { Flipper.enable(:fairgrounds) }
  teardown { Flipper.disable(:fairgrounds) }

  setup do
    @player = create_user(username: "player")
    sign_in_as(@player)
    FileUtils.mkdir_p(BODIES)
  end

  test "the server replays each fixture run and saves its own score" do
    RUNS.each_value do |run|
      run_id = play_arcade("market", run["moves"], seed: run["seed"])
      finish_arcade(run_id, run["moves"], score: 1, won: !run["won"])
      assert_response :success, run["name"]
      assert_equal [ run["score"], run["won"] ], response.parsed_body.values_at("score", "won"), run["name"]
      File.write(BODIES.join("market-#{run["name"]}.json"), response.body)
    end

    saved = @player.arcade_runs.order(:id).map { [ it.score, it.moves, it.won ] }
    assert_equal(RUNS.values.map { [ it["score"], it["moves"].size, it["won"] ] }, saved)
  end

  test "the replay ends on the fixture's board" do
    RUNS.each_value do |run|
      game = Arcade::Market.new(ArcadeSeeds::Rng.new(run["seed"]))
      run["moves"].each { |from, to| assert game.swap(from, to), "#{run["name"]} swap #{from}-#{to}" }
      assert game.over?
      assert_equal run["board"].flatten, game.board, run["name"]
    end
  end

  test "a refused, misplaced, extra or malformed swap, or a run not played out, is refused" do
    run = RUNS.fetch("loss")
    moves = run["moves"]
    refused = (0...Arcade::Market::SIZE - 1).map { [ it, it + 1 ] }
                                            .find { |swap| !Arcade::Market.new(ArcadeSeeds::Rng.new(run["seed"])).swap(*swap) }
    [ refused, [ 0, 2 ], [ 6, 7 ], [ 48, 55 ], { "from" => 0 }, 3 ].each do |swap|
      run_id = play_arcade("market", [], seed: run["seed"])
      step_arcade(run_id, 1, [ swap ])
      assert_response :unprocessable_content, swap.inspect
    end

    run_id = play_arcade("market", moves, seed: run["seed"])
    step_arcade(run_id, moves.size + 1, [ moves.first ])
    assert_response :unprocessable_content, "after the last move"

    run_id = play_arcade("market", moves[0...-1], seed: run["seed"])
    finish_arcade(run_id, moves[0...-1])
    assert_response :unprocessable_content, "not over"
    assert_empty @player.arcade_runs
  end

  test "swaps faster than 300ms each are refused" do
    run = RUNS.fetch("loss")
    freeze_time
    play_arcade("market", run["moves"].first(11), seed: run["seed"], played: 1.second)
    assert_response :unprocessable_content
    assert_equal (1_000 + ArcadePlay::SLACK_MS) / Arcade::Market::MIN_MOVE_MS, @player.arcade_plays.sole.moves.size
  end
end
