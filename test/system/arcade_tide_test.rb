# frozen_string_literal: true

require "application_system_test_case"

# Ways it could fail: the board never draws, a key doesn't aim or fire, a shot snaps or pops differently in the
# browser than the engine, the ceiling never drops so the run can't be lost, the run ends without a result line,
# the shots go too fast for the verifier so the run isn't saved, or the best doesn't update in the panel.
module ArcadeTideSteps
  SEED = 4242
  # Found with the engine for SEED. Angles are tenths of a degree; the aim starts at 900 and a key turns it 10.
  WINNING_SHOTS = [ 100, 270, 370, 140, 110, 220, 480, 190, 110, 500, 100, 1130, 290, 290, 100, 110, 140, 100, 110,
                    120, 100, 100, 120, 110, 560, 100, 100 ].freeze
  LOSING_SHOTS = [ 900 ] * 8

  def with_seed(seed)
    original = Arcade::Rng.method(:new_seed)
    Arcade::Rng.define_singleton_method(:new_seed) { seed }
    yield
  ensure
    Arcade::Rng.define_singleton_method(:new_seed, original)
  end

  def open_tide
    visit "/map/arcade"
    assert eventually { page.evaluate_script("document.querySelector('.arcade-spot').hidden === false") }, "the islet frame settles"
    click_on "Tide Pop"
    new_run
  end

  def new_run
    @aim = 900
    @shots = 0
    assert eventually { page.evaluate_script("document.querySelector('.arcade-tide [data-field=next]')?.dataset.kind?.length === 1") }
    assert_no_selector ".arcade-tide .tide__result"
    sleep 0.5
  end

  def play(shots)
    board = find(".arcade-tide")
    shots.each do |angle|
      turns = (angle - @aim) / 10
      board.send_keys(*([ turns.positive? ? :left : :right ] * turns.abs), :space)
      @aim = angle
      @shots += 1
      assert_selector ".arcade-tide [data-field=meter] i.is-filled", count: @shots % 6, wait: 3
      sleep 0.47
    end
  end

  def set_theme(theme)
    page.execute_script("document.documentElement.dataset.theme = #{theme.to_json}")
  end
end

class ArcadeTideSystemTest < ApplicationSystemTestCase
  include ArcadeTideSteps

  setup { Flipper.enable(:fairgrounds) }
  teardown { Flipper.disable(:fairgrounds) }

  setup do
    @player = sign_in_as(create_user(username: "player"))
  end

  test "a fixed seed plays to a win, then to a loss, and the best updates" do
    visit "/home"
    chrome = page.evaluate_script("[window.outerWidth - window.innerWidth, window.outerHeight - window.innerHeight]")
    page.current_window.resize_to(1440 + chrome[0], 900 + chrome[1])

    with_seed(SEED) do
      open_tide
      assert page.evaluate_script("document.activeElement.matches('.arcade-tide')"), "the board has focus"

      play(WINNING_SHOTS.first(8))
      screenshot "arcade/tide-1440-light"
      set_theme("dark")
      screenshot "arcade/tide-1440-dark"
      set_theme("light")

      play(WINNING_SHOTS.drop(8))
      assert_selector ".arcade-tide .tide__result", text: "Popped 70 bubbles."
      assert_selector ".arcade__game[data-game=tide] [data-field=best]", text: "800"
      screenshot "arcade/tide-1440-won"
      assert_equal [ [ 800, true, 27 ] ], @player.arcade_runs.where(game: "tide").pluck(:score, :won, :moves)

      click_on "New game"
      new_run
      play(LOSING_SHOTS)
      assert_selector ".arcade-tide .tide__result", text: "The tide came in."
      screenshot "arcade/tide-1440-lost"
      assert eventually { @player.arcade_runs.where(game: "tide", won: false).exists? }
      assert_selector ".arcade__game[data-game=tide] [data-field=best]", text: "800"

      click_on "Games"
      assert_selector ".arcade__tile[data-game=tide] [data-field=best]", text: "Best 800"
    end
  end
end

class ArcadeTideMobileSystemTest < ApplicationSystemTestCase
  setup { Flipper.enable(:fairgrounds) }
  teardown { Flipper.disable(:fairgrounds) }

  include ArcadeTideSteps

  # Firefox won't shrink a window below 500px, so phones are emulated in Chrome.
  driven_by :selenium, using: :headless_chrome, options: { name: :mobile_chrome } do |options|
    options.add_emulation(device_metrics: { width: MobileViewport::WIDTH, height: MobileViewport::HEIGHT,
                                            pixelRatio: 2, touch: true, mobile: true })
  end

  test "on a phone the board and its score fit above the panel" do
    sign_in_as(create_user(username: "player"))
    with_seed(SEED) do
      open_tide
      play(WINNING_SHOTS.first(4))
      page.execute_script("window.scrollTo(0, 0)")

      canvas = page.evaluate_script("document.querySelector('.arcade-tide canvas').getBoundingClientRect().toJSON()")
      x = (canvas["left"] + canvas["width"] / 2).round
      y = (canvas["top"] + canvas["height"] * 0.8).round
      finger = Selenium::WebDriver::Interactions.pointer(:touch, name: "finger")
      page.driver.browser.action(devices: [ finger ])
          .move_to_location(x, y).pointer_down(:left).move_to_location(x - 40, y - 60).pointer_up(:left).perform
      assert_selector ".arcade-tide [data-field=meter] i.is-filled", count: 5, wait: 3
      hud = page.evaluate_script("document.querySelector('.arcade-tide .tide__hud').getBoundingClientRect().toJSON()")
      board = page.evaluate_script("document.querySelector('.arcade-tide').getBoundingClientRect().toJSON()")
      assert_operator hud["bottom"], :<=, board["bottom"], "the score row fits inside the board"
      assert_equal MobileViewport::WIDTH, page.evaluate_script("document.documentElement.scrollWidth"), "no sideways scroll"
      screenshot "arcade/tide-390-light"
      set_theme("dark")
      screenshot "arcade/tide-390-dark"
    end
  end
end
