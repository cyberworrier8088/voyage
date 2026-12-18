# frozen_string_literal: true

require "test_helper"
require_relative "../support/arcade_seeds"

# Ways it could fail: the server sends a different board from the one its draws deal, a tap flips the wrong
# lanterns, a record is saved for taps that leave the board mixed, for taps off the board or
# after the board was finished, or with the client's score instead of the taps it sent; a dark board is
# refused, saved as lit or paid against the lit par; the scramble deals boards that are closer to one
# outcome than the other, or a tap or two from finished; a par is more taps than the board needs.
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
    assert_equal [ FIXTURE["start"], FIXTURE["par"], FIXTURE["dark_par"] ], [ board.lit, board.par, board.dark_par ]
    assert_equal FIXTURE["lit"], Arcade::Lights.play(board, FIXTURE["moves"]).lit
    assert Arcade::Lights.play(board, FIXTURE["dark_moves"]).dark?
  end

  test "a lit board is saved with the server's tap count" do
    run_id = start_run
    assert_equal({ "lit" => FIXTURE["start"], "par" => FIXTURE["par"], "dark_par" => FIXTURE["dark_par"] },
                 response.parsed_body["board"])
    finish_arcade(run_id, FIXTURE["moves"], score: 3, won: true)
    assert_response :success
    File.write(BODIES.join("lights-finish.json"), response.body)
    run = @player.arcade_runs.sole
    assert_equal [ "lights", "small", FIXTURE["moves"].size, true, "lit" ], [ run.game, run.variant, run.score, run.won, run.outcome ]
  end

  test "a dark board is saved as a dark outcome and paid against the dark par" do
    Flipper.enable(:silver_shells)
    finish_arcade(start_run, FIXTURE["dark_moves"], score: 3, won: true)
    assert_response :success
    File.write(BODIES.join("lights-finish-dark.json"), response.body)
    run = @player.arcade_runs.sole
    assert_equal [ FIXTURE["dark_par"], true, "dark" ], [ run.score, run.won, run.outcome ]
    assert_equal Arcade::LIGHTS_SHELLS["small"], response.parsed_body["shells"], "finished dark at the dark par"
    assert_equal "dark", response.parsed_body["outcome"]

    # The fixture's two pars are equal, so a board with a lower lit par shows which one the payout uses.
    board = Arcade::Lights.opening(ArcadeSeeds::Rng.new(FIXTURE["seed"]), FIXTURE["variant"]).with(par: 1)
    shells = Arcade.game("lights")[:shells]
    assert_equal Arcade::LIGHTS_SHELLS["small"], shells.call(5, Arcade::Lights.play(board, FIXTURE["dark_moves"]), "small")
    assert_equal 1, shells.call(7, Arcade::Lights.play(board, FIXTURE["moves"]), "small")

    finish_arcade(start_run, FIXTURE["moves"], score: 3, won: true)
    assert_equal({ "lit" => 1, "dark" => 1 }, ArcadeRun.lights_outcomes)
  ensure
    Flipper.disable(:silver_shells)
  end

  test "every dealt board is as close to one outcome as the other, and never a tap or two from finished" do
    Arcade::Lights::SIZES.each do |variant, size|
      # Small Park-Miller seeds all give a low first draw, so the seeds are spread over the modulus.
      pars = (1..200).map do |seed|
        Arcade::Lights.opening(ArcadeSeeds::Rng.new(seed * 10_000_019), variant).then { [ it.par, it.dark_par ] }
      end
      assert_operator pars.flatten.min, :>=, size[:least], variant
      assert_operator pars.map { (it[0] - it[1]).abs }.max, :<=, size[:gap], variant
      lit, dark = pars.transpose.map { it.sum / it.size.to_f }
      assert_in_delta lit, dark, 0.25, "#{variant}: lit par #{lit}, dark par #{dark}"
    end
  end

  test "no tap set shorter than the par finishes the fixture's board" do
    board = Arcade::Lights.opening(ArcadeSeeds::Rng.new(FIXTURE["seed"]), FIXTURE["variant"])
    cells = board.rows.each_with_index.flat_map { |length, row| Array.new(length) { [ row, it ] } }
    shorter = (1...FIXTURE["par"]).any? do |size|
      cells.combination(size).any? { |taps| taps.reduce(board) { |dealt, cell| dealt.flip(*cell) }.finished? }
    end
    assert_not shorter
  end

  test "taps that leave the board mixed, leave the board, or follow the win are refused" do
    moves = FIXTURE["moves"]
    [ moves[0...-1], moves[0...-1] + [ [ 9, 0 ] ], moves + [ moves.last ] ].each do |attempt|
      finish_arcade(start_run, attempt, score: attempt.size, won: true)
      assert_response :unprocessable_content, attempt.inspect
    end
    assert_empty @player.arcade_runs
  end

  test "a board finished faster than its taps can be made is refused" do
    taps = FIXTURE["moves"]
    quick = (taps.size * Arcade::Lights::MIN_MOVE_MS - 100) / 1000.0
    run_id = play_arcade("lights", [], seed: FIXTURE["seed"], variant: FIXTURE["variant"], played: quick.seconds)
    finish_arcade(run_id, taps, score: taps.size, won: true)
    assert_response :unprocessable_content
    assert_empty @player.arcade_runs

    travel 1.second
    finish_arcade(run_id, taps, score: taps.size, won: true)
    assert_response :success
    File.write(BODIES.join("lights-finish-after-wait.json"), response.body)
  end

  private

  def start_run = play_arcade("lights", [], seed: FIXTURE["seed"], variant: FIXTURE["variant"], played: 1.minute)
end
