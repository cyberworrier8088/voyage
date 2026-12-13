# frozen_string_literal: true

require "test_helper"
require_relative "../support/arcade_seeds"

# Ways a record could be faked: finishing someone else's run, finishing a run twice, finishing past the
# run's expiry, starting a game or board size that doesn't exist, playing moves faster than the time
# played allows, or reading draws ahead of the moves that make them.
class ArcadeTest < ActionDispatch::IntegrationTest
  include ArcadeSeeds

  BODIES = Rails.root.join("tmp/screenshots/arcade")
  LIGHTS = JSON.parse(Rails.root.join("test/fixtures/files/arcade/lights.json").read)
  TIDE_LOSS = JSON.parse(Rails.root.join("test/fixtures/files/arcade/tide.json").read)["runs"].find { it["name"] == "loss" }

  setup { Flipper.enable(:fairgrounds) }
  teardown { Flipper.disable(:fairgrounds) }
  teardown { Flipper.disable(:silver_shells) }

  setup do
    @player = create_user(username: "player")
    sign_in_as(@player)
    FileUtils.mkdir_p(BODIES)
  end

  test "with the fairgrounds flag off, the islet, its page and its endpoints are hidden" do
    Flipper.disable(:fairgrounds)

    get root_path
    assert_response :success
    assert_select "a[href=?]", map_region_path("arcade"), count: 0
    assert_select "[data-controller~=arcade]", count: 0

    get map_region_path("arcade")
    assert_response :not_found

    post arcade_start_path, params: { game: "tide" }, as: :json
    assert_response :not_found
    assert_empty @player.arcade_runs
  end

  test "a run is saved once and reported as the new best" do
    run_id = play_arcade("tide", TIDE_LOSS["moves"], seed: TIDE_LOSS["seed"], played: 30.seconds)
    finish_arcade(run_id, TIDE_LOSS["moves"], score: 1)
    assert_response :success
    assert_equal({ "score" => 450, "won" => false, "record" => true, "best" => { "score" => 450, "moves" => 18, "won" => false } },
                 response.parsed_body)
    File.write(BODIES.join("finish.json"), response.body)

    finish_arcade(run_id, TIDE_LOSS["moves"], score: 1)
    assert_response :conflict

    saved = @player.arcade_runs.sole
    assert_equal [ "tide", nil, 450, 18, false ], [ saved.game, saved.variant, saved.score, saved.moves, saved.won ]
    assert_in_delta 30_000, saved.duration_ms, 1_000
  end

  # A seed would let a script play the whole run out ahead of time. So would the draws for the next
  # bubble, before the shot that deals it.
  test "the browser gets each draw only after the move that makes it" do
    seed_arcade(TIDE_LOSS["seed"])
    post arcade_start_path, params: { game: "tide" }, as: :json
    assert_response :success
    start = response.parsed_body
    File.write(BODIES.join("start.json"), response.body)
    assert_equal %w[draws moves run_id step tick], start.keys.sort
    assert_equal 43 + 2, start["draws"].size, "the opening board, the bubble in the shooter and the one after it"

    travel 1.minute
    step_arcade(start["run_id"], 1, TIDE_LOSS["moves"].first(1))
    assert_response :success
    made = response.parsed_body["draws"]
    assert_includes 0..2, made.size

    step_arcade(start["run_id"], 1, TIDE_LOSS["moves"].first(1))
    assert_equal made, response.parsed_body["draws"], "a step sent again gets the same draws"
    step_arcade(start["run_id"], 1, [ Arcade::Tide::MIN_ANGLE ])
    assert_response :conflict, "a consumed step can't be played another way"
    step_arcade(start["run_id"], 3, TIDE_LOSS["moves"][1, 1])
    assert_response :conflict, "steps can't be skipped"

    get arcade_run_path(run_id: start["run_id"])
    assert_equal start["draws"] + made, response.parsed_body["draws"]
    assert_equal TIDE_LOSS["moves"].first(1), response.parsed_body["moves"]
  ensure
    unseed_arcade
  end

  test "Harbor Lights starts from its board, without the taps that scrambled it" do
    seeding_arcade(LIGHTS["seed"]) { post arcade_start_path, params: { game: "lights", variant: LIGHTS["variant"] }, as: :json }
    assert_equal %w[board run_id], response.parsed_body.keys.sort
    assert_equal LIGHTS["lit"].first.size, response.parsed_body.dig("board", "lit").first.size

    step_arcade(response.parsed_body["run_id"], 1, [ [ 0, 0 ] ])
    assert_response :unprocessable_content
  end

  test "a lower score is the best only on a won run" do
    Flipper.enable(:silver_shells)
    moves = LIGHTS["moves"]
    # The fixture taps [2, 0] twice, and the two taps cancel out.
    shortest = moves.excluding([ [ 2, 0 ] ])
    lights_run(moves)
    assert response.parsed_body["record"]
    assert_equal Arcade::LIGHTS_SHELLS["small"] - 2, response.parsed_body["shells"], "two taps over par"

    lights_run(shortest.first(6), status: :unprocessable_content)
    lights_run(shortest)
    assert response.parsed_body["record"]
    assert_equal 7, response.parsed_body.dig("best", "score")
    assert_equal Arcade::LIGHTS_SHELLS["small"], response.parsed_body["shells"], "solved at par"
    File.write(BODIES.join("finish-lights-record.json"), response.body)

    lights_run(moves)
    assert_not response.parsed_body["record"]
    assert_equal 7, response.parsed_body.dig("best", "score")
    assert_equal [ 9, 7, 9 ], @player.arcade_runs.order(:id).pluck(:score)
  end

  test "records hold the best run of each game and board size" do
    other = create_user(username: "other")
    { [ "lights", "small" ] => [ [ 8, true ], [ 5, true ], [ 2, false ] ],
      [ "lights", "large" ] => [ [ 14, true ] ],
      [ "tide", nil ] => [ [ 300, false ], [ 1_200, false ], [ 500, true ] ] }.each do |(game, variant), runs|
      runs.each do |score, won|
        @player.arcade_runs.create!(game: game, variant: variant, score: score, moves: score, won: won, duration_ms: 60_000,
                                    run_id: SecureRandom.uuid)
      end
    end
    other.arcade_runs.create!(game: "tide", score: 9_999, moves: 10, won: true, duration_ms: 60_000, run_id: SecureRandom.uuid)

    records = ArcadeRun.records_for(@player).map { [ it.game, it.variant, it.score ] }
    assert_equal [ [ "lights", "large", 14 ], [ "lights", "small", 5 ], [ "tide", nil, 1_200 ] ], records
    assert_empty ArcadeRun.records_for(create_user(username: "newcomer"))
  end

  test "moves played faster than the time allows are refused" do
    freeze_time
    run_id = play_arcade("tide", TIDE_LOSS["moves"].first(6), seed: TIDE_LOSS["seed"], played: 0.seconds)
    assert_response :unprocessable_content
    assert_equal ArcadePlay::SLACK_MS / Arcade::Tide::MIN_MOVE_MS, @player.arcade_plays.sole.moves.size

    travel 1.minute
    step_arcade(run_id, 6, TIDE_LOSS["moves"][5, 1])
    assert_response :success, "the same move is taken once the time allows it"

    finish_arcade(run_id, TIDE_LOSS["moves"])
    assert_response :unprocessable_content, "moves the server never got"
    assert_empty @player.arcade_runs
  end

  test "another member's run, an unknown run and an expired run save nothing" do
    run_id = play_arcade("tide", TIDE_LOSS["moves"], seed: TIDE_LOSS["seed"])

    sign_in_as(create_user(username: "thief"))
    finish_arcade(run_id, TIDE_LOSS["moves"])
    assert_response :not_found
    step_arcade(run_id, 19, [ 900 ])
    assert_response :not_found

    sign_in_as(@player)
    finish_arcade(SecureRandom.uuid, TIDE_LOSS["moves"])
    assert_response :not_found

    travel ArcadePlay::TTL
    finish_arcade(run_id, TIDE_LOSS["moves"])
    assert_response :unprocessable_content
    assert_equal 0, ArcadeRun.count
  end

  test "unknown games and board sizes can't be started" do
    [ { game: "chess" }, { game: "lights" }, { game: "lights", variant: "huge" }, { game: "tide", variant: "small" } ].each do |params|
      post arcade_start_path, params: params, as: :json
      assert_response :unprocessable_content, params.inspect
    end
  end

  private

  def lights_run(moves, status: :success)
    run_id = play_arcade("lights", moves, seed: LIGHTS["seed"], variant: LIGHTS["variant"], played: 1.minute)
    finish_arcade(run_id, moves, score: moves.size, won: true)
    assert_response status
  end
end
