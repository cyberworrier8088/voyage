# frozen_string_literal: true

require "test_helper"

# Ways it could fail: the Ruby engine deals a different board from the browser's for the same seed, a tap
# flips the wrong lanterns, a record is saved for taps that leave a lantern dark, for taps off the board or
# after the board was lit, or with the client's score instead of the taps it sent.
# test/system/arcade_lights_test.rb runs the same fixture through app/javascript/arcade/lights.js.
class ArcadeLightsTest < ActionDispatch::IntegrationTest
  FIXTURE = JSON.parse(Rails.root.join("test/fixtures/files/arcade/lights.json").read)
  BODIES = Rails.root.join("tmp/screenshots/arcade")

  setup { Flipper.enable(:fairgrounds) }
  teardown { Flipper.disable(:fairgrounds) }

  setup do
    @player = sign_in_as(create_user(username: "player"))
    FileUtils.mkdir_p(BODIES)
  end

  test "the fixture's seed deals its board and its taps light every lantern" do
    board = Arcade::Lights.start(FIXTURE["seed"], FIXTURE["variant"])
    assert_equal [ FIXTURE["start"], FIXTURE["par"] ], [ board.lit, board.par ]
    assert_equal FIXTURE["lit"], Arcade::Lights.replay(FIXTURE["seed"], FIXTURE["variant"], FIXTURE["moves"]).lit
  end

  test "a lit board is saved with the server's tap count" do
    token = start_run
    travel 1.minute do
      post arcade_finish_path, params: { token: token, moves: FIXTURE["moves"], score: 3, won: true }, as: :json
      assert_response :success
      File.write(BODIES.join("lights-finish.json"), response.body)
    end
    run = @player.arcade_runs.sole
    assert_equal [ "lights", "small", FIXTURE["moves"].size, true ], [ run.game, run.variant, run.score, run.won ]
  end

  test "taps that leave a lantern dark, leave the board, or follow the win are refused" do
    moves = FIXTURE["moves"]
    [ moves[0...-1], moves[0...-1] + [ [ 9, 0 ] ], moves + [ moves.last ] ].each do |attempt|
      token = start_run
      travel 1.minute do
        post arcade_finish_path, params: { token: token, moves: attempt, score: attempt.size, won: true }, as: :json
        assert_response :unprocessable_content, attempt.inspect
      end
    end
    assert_empty @player.arcade_runs
  end

  private

  def start_run
    original = Arcade::Rng.method(:new_seed)
    Arcade::Rng.define_singleton_method(:new_seed) { FIXTURE["seed"] }
    post arcade_start_path, params: { game: "lights", variant: FIXTURE["variant"] }, as: :json
    assert_equal FIXTURE["seed"], response.parsed_body["seed"]
    response.parsed_body["token"]
  ensure
    Arcade::Rng.define_singleton_method(:new_seed, original)
  end
end
