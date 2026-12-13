# frozen_string_literal: true

require "test_helper"

# Ways a record could be faked: finishing someone else's run, finishing a run twice, holding a token
# past its expiry, starting a game or board size that doesn't exist, or reporting more moves than the
# time played allows.
class ArcadeTest < ActionDispatch::IntegrationTest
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
    post arcade_start_path, params: { game: "tide" }, as: :json
    assert_response :success
    assert_includes 1..(Arcade::Rng::MODULUS - 1), response.parsed_body["seed"]
    File.write(BODIES.join("start.json"), response.body)

    token = start_with_seed("tide", TIDE_LOSS["seed"])
    travel 30.seconds do
      post arcade_finish_path, params: { token: token, moves: TIDE_LOSS["moves"], score: 1, won: false }, as: :json
      assert_response :success
      assert_equal({ "score" => 450, "won" => false, "record" => true, "best" => { "score" => 450, "moves" => 18, "won" => false } },
                   response.parsed_body)
      File.write(BODIES.join("finish.json"), response.body)

      post arcade_finish_path, params: { token: token, moves: TIDE_LOSS["moves"], score: 1, won: false }, as: :json
      assert_response :conflict
    end

    saved = @player.arcade_runs.sole
    assert_equal [ "tide", nil, 450, 18, false ], [ saved.game, saved.variant, saved.score, saved.moves, saved.won ]
    assert_in_delta 30_000, saved.duration_ms, 1_000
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

  test "a run that ends faster than its moves could be played is refused" do
    token = start_with_seed("tide", TIDE_LOSS["seed"])

    travel 2.seconds do
      post arcade_finish_path, params: { token: token, moves: TIDE_LOSS["moves"], score: 450, won: false }, as: :json
      assert_response :unprocessable_content
      File.write(BODIES.join("finish-refused.json"), response.body)
    end
    assert_empty @player.arcade_runs
  end

  test "another member's token, a forged token and an expired token save nothing" do
    post arcade_start_path, params: { game: "market" }, as: :json
    token = response.parsed_body["token"]

    sign_in_as(create_user(username: "thief"))
    travel 1.minute do
      post arcade_finish_path, params: { token: token, moves: [ 1 ], score: 10, won: false }, as: :json
      assert_response :unprocessable_content
    end

    sign_in_as(@player)
    travel 1.minute do
      post arcade_finish_path, params: { token: "#{token}x", moves: [ 1 ], score: 10, won: false }, as: :json
      assert_response :unprocessable_content
    end

    travel ArcadeController::RUN_TTL + 1.minute do
      post arcade_finish_path, params: { token: token, moves: [ 1 ], score: 10, won: false }, as: :json
      assert_response :unprocessable_content
    end
    assert_equal 0, ArcadeRun.count
  end

  test "unknown games and board sizes can't be started" do
    [ { game: "chess" }, { game: "lights" }, { game: "lights", variant: "huge" }, { game: "tide", variant: "small" } ].each do |params|
      post arcade_start_path, params: params, as: :json
      assert_response :unprocessable_content, params.inspect
    end
  end

  private

  def start_with_seed(game, seed)
    original = Arcade::Rng.method(:new_seed)
    Arcade::Rng.define_singleton_method(:new_seed) { seed }
    post arcade_start_path, params: { game: game }, as: :json
    response.parsed_body["token"]
  ensure
    Arcade::Rng.define_singleton_method(:new_seed, original)
  end

  def lights_run(moves, status: :success)
    original = Arcade::Rng.method(:new_seed)
    Arcade::Rng.define_singleton_method(:new_seed) { LIGHTS["seed"] }
    post arcade_start_path, params: { game: "lights", variant: LIGHTS["variant"] }, as: :json
    token = response.parsed_body["token"]
    travel 1.minute do
      post arcade_finish_path, params: { token: token, moves: moves, score: moves.size, won: true }, as: :json
      assert_response status
    end
  ensure
    Arcade::Rng.define_singleton_method(:new_seed, original)
  end
end
