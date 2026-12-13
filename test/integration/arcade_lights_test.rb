# frozen_string_literal: true

require "test_helper"
require_relative "../support/arcade_seeds"

# Ways it could fail: the server sends a different board from the one its draws deal, a tap flips the wrong
# lanterns, a record is saved for taps that leave a lantern dark, for taps off the board or
# after the board was lit, or with the client's score instead of the taps it sent.
# test/system/arcade_lights_test.rb runs the same fixture through app/javascript/arcade/lights.js.
class ArcadeLightsTest < ActionDispatch::IntegrationTest
  include ArcadeSeeds

  FIXTURE = JSON.parse(Rails.root.join("test/fixtures/files/arcade/lights.json").read)
  BODIES = Rails.root.join("tmp/screenshots/arcade")

  setup { Flipper.enable(:fairgrounds) }
  teardown { Flipper.disable(:fairgrounds) }

  setup do
    @player = sign_in_as(create_user(username: "player"))
    FileUtils.mkdir_p(BODIES)
  end

  test "the fixture's draws deal its board and its taps light every lantern" do
    board = Arcade::Lights.opening(ArcadeSeeds::Rng.new(FIXTURE["seed"]), FIXTURE["variant"])
    assert_equal [ FIXTURE["start"], FIXTURE["par"] ], [ board.lit, board.par ]
    assert_equal FIXTURE["lit"], Arcade::Lights.play(board, FIXTURE["moves"]).lit
  end

  test "a lit board is saved with the server's tap count" do
    run_id = start_run
    assert_equal({ "lit" => FIXTURE["start"], "par" => FIXTURE["par"] }, response.parsed_body["board"])
    finish_arcade(run_id, FIXTURE["moves"], score: 3, won: true)
    assert_response :success
    File.write(BODIES.join("lights-finish.json"), response.body)
    run = @player.arcade_runs.sole
    assert_equal [ "lights", "small", FIXTURE["moves"].size, true ], [ run.game, run.variant, run.score, run.won ]
  end

  test "taps that leave a lantern dark, leave the board, or follow the win are refused" do
    moves = FIXTURE["moves"]
    [ moves[0...-1], moves[0...-1] + [ [ 9, 0 ] ], moves + [ moves.last ] ].each do |attempt|
      finish_arcade(start_run, attempt, score: attempt.size, won: true)
      assert_response :unprocessable_content, attempt.inspect
    end
    assert_empty @player.arcade_runs
  end

  private

  def start_run = play_arcade("lights", [], seed: FIXTURE["seed"], variant: FIXTURE["variant"], played: 1.minute)
end
