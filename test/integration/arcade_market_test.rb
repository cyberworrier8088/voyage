# frozen_string_literal: true

require "test_helper"

# test/fixtures/files/arcade/market.json is played through arcade/market.js by test/system/arcade_market_test.rb,
# so the two engines agree when both pass. Ways a run could be misjudged: the deal, refill or reshuffle draws
# in a different order, cascades score or clear differently, a stall doesn't open the next one, the client's
# score is trusted, or a swap that matches nothing, a swap between tiles that aren't neighbours, a move after
# the last one, an unfinished run or a malformed move is accepted.
class ArcadeMarketTest < ActionDispatch::IntegrationTest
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
      finish(run, moves: run["moves"], score: 1, won: !run["won"])
      assert_response :success, run["name"]
      assert_equal [ run["score"], run["won"] ], response.parsed_body.values_at("score", "won"), run["name"]
      File.write(BODIES.join("market-#{run["name"]}.json"), response.body)
    end

    saved = @player.arcade_runs.order(:id).map { [ it.score, it.moves, it.won ] }
    assert_equal(RUNS.values.map { [ it["score"], it["moves"].size, it["won"] ] }, saved)
  end

  test "the replay ends on the fixture's board" do
    RUNS.each_value do |run|
      game = Arcade::Market.new(run["seed"])
      run["moves"].each { |from, to| assert game.swap(from, to), "#{run["name"]} swap #{from}-#{to}" }
      assert game.over?
      assert_equal run["board"].flatten, game.board, run["name"]
    end
  end

  test "a run with a refused, misplaced, extra or malformed move, or one not played out, is not saved" do
    run = RUNS.fetch("loss")
    refused = (0...Arcade::Market::SIZE - 1).map { [ it, it + 1 ] }.find { |swap| !Arcade::Market.new(run["seed"]).swap(*swap) }
    {
      "refused swap" => [ refused, *run["moves"] ],
      "not neighbours" => [ [ 0, 2 ], *run["moves"] ],
      "across rows" => [ [ 6, 7 ], *run["moves"] ],
      "off the board" => [ [ 48, 55 ], *run["moves"] ],
      "after the last move" => [ *run["moves"], run["moves"].first ],
      "not over" => run["moves"][0...-1],
      "malformed" => [ { "from" => 0 }, *run["moves"] ]
    }.each do |label, moves|
      finish(run, moves: moves, score: run["score"], won: false)
      assert_response :unprocessable_content, label
    end
    assert_empty @player.arcade_runs
  end

  test "a run played faster than 300ms a swap is not saved" do
    run = RUNS.fetch("loss")
    finish(run, moves: run["moves"], score: run["score"], won: false, after: 3.seconds)
    assert_response :unprocessable_content
  end

  private

  def finish(run, moves:, score:, won:, after: 1.minute)
    original = Arcade::Rng.method(:new_seed)
    begin
      Arcade::Rng.define_singleton_method(:new_seed) { run["seed"] }
      post arcade_start_path, params: { game: "market" }, as: :json
    ensure
      Arcade::Rng.define_singleton_method(:new_seed, original)
    end
    assert_equal run["seed"], response.parsed_body["seed"]
    travel(after) do
      post arcade_finish_path, params: { token: response.parsed_body["token"], moves: moves, score: score, won: won }, as: :json
    end
  end
end
