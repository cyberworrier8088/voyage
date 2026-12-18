# frozen_string_literal: true

require "application_system_test_case"
require_relative "../support/arcade_seeds"

# Ways it could fail: the browser shows a different board from the one the server dealt, the
# lanterns don't fit the board at 1440 or 390, arrow keys skip or trap focus, Enter doesn't flip, the win
# isn't reported or its best never shows, the size options don't start a new board, or dark mode turns the
# dark lanterns pale; a board with every lantern dark keeps taking taps or is saved as lit; the outline
# marks lanterns a tap wouldn't flip, or goes away after a click while the pointer is still on the lantern;
# the intro's counts don't move after a finish.
# test/integration/arcade_lights_test.rb runs the same fixture through Arcade::Lights.
module ArcadeLightsSteps
  FIXTURE = JSON.parse(Rails.root.join("test/fixtures/files/arcade/lights.json").read)

  # A module imported from WebDriver's script doesn't see the page's import map, so the engine runs in a page script.
  ENGINE = <<~JS
    const script = document.createElement("script")
    script.type = "module"
    script.nonce = document.querySelector("script[nonce]").nonce
    script.textContent = `
      import { start, apply, allDark } from "arcade/lights"
      const first = start(#{FIXTURE.slice("par", "dark_par").merge(lit: FIXTURE["start"]).to_json}, #{FIXTURE["variant"].to_json})
      const last = #{FIXTURE["moves"].to_json}.reduce(apply, first)
      const dark = #{FIXTURE["dark_moves"].to_json}.reduce(apply, first)
      window.lightsEngine = { start: first.lit, par: first.par, dark_par: first.darkPar, lit: last.lit, dark: allDark(dark.lit) }
    `
    document.head.append(script)
  JS

  def run_engine
    execute_script(ENGINE)
    eventually { evaluate_script("window.lightsEngine") }
  end

  include ArcadeSeeds

  def self.included(base)
    base.setup { seed_arcade(FIXTURE["seed"]) }
    base.teardown { unseed_arcade }
  end

  def open_lights(size = "Small")
    visit "/map/arcade"
    start_lights(size)
  end

  def start_lights(size)
    click_on "Harbor Lights"
    click_on size
    assert_selector ".arcade__sizes button[aria-pressed=true]", text: size
    click_on "Play"
    assert_selector ".arcade-lights .lights__lantern", minimum: 24
  end

  # The server refuses a board finished faster than Arcade::Lights::MIN_MOVE_MS a tap.
  def wait_out(taps) = sleep(taps * Arcade::Lights::MIN_MOVE_MS / 1000.0)

  def lantern(row, col)
    find(".lights__lantern[data-row='#{row}'][data-col='#{col}']")
  end

  def go_dark(size = "Small")
    execute_script("document.cookie = 'theme=dark; path=/'")
    open_lights(size)
    assert_equal "dark", evaluate_script("document.documentElement.dataset.theme")
  end
end

class ArcadeLightsSystemTest < ApplicationSystemTestCase
  include ArcadeLightsSteps

  setup { Flipper.enable(:fairgrounds) }
  teardown { Flipper.disable(:fairgrounds) }

  setup do
    @player = sign_in_as(create_user(username: "player"))
  end

  test "the fixture plays to a win by keyboard and pointer, and the best shows in the game view and on its tile" do
    visit "/home"
    resize_viewport(1440, 900)
    open_lights
    assert_equal FIXTURE.slice("start", "par", "dark_par", "lit").merge("dark" => true), run_engine

    assert_selector ".lights__lantern", count: 24
    assert_equal [ "0", FIXTURE["par"].to_s, FIXTURE["dark_par"].to_s ], all(".lights__counts dd").map(&:text)
    assert_equal FIXTURE["start"].flatten, all(".lights__lantern").map { it[:class].include?("is-lit") }
    assert_selector "button[aria-label='Row 2, lantern 5, dark']"

    find(".arcade-lights").send_keys(:down)
    assert_equal "Row 1, lantern 1, dark", page.active_element[:"aria-label"]
    page.active_element.send_keys(:down, :right)
    assert_equal "Row 2, lantern 3, lit", page.active_element[:"aria-label"]
    assert_equal [ [ 0, 1 ], [ 0, 2 ], [ 1, 1 ], [ 1, 2 ], [ 1, 3 ], [ 2, 2 ], [ 2, 3 ] ], outlined, "keyboard focus outlines the tap's lanterns"
    page.active_element.send_keys(:enter)
    assert_equal "Row 2, lantern 3, dark", page.active_element[:"aria-label"]
    assert_equal "off", page.active_element[:"data-flip"]
    assert_selector ".lights__lantern[data-flip=on]"
    assert_equal 1, all(".lights__lantern[tabindex='0']").size

    lantern(3, 0).hover
    assert_equal [ [ 2, 0 ], [ 2, 1 ], [ 3, 0 ], [ 3, 1 ], [ 4, 0 ] ], outlined, "the pointer outlines the tap's lanterns"
    screenshot "arcade/lights-1440-light-play"

    page.active_element.send_keys(:escape)
    assert_selector "dialog[open]", text: "End this run?"
    click_on "Keep playing"
    assert_selector ".lights__lantern", count: 24

    lantern(3, 0).click
    assert_equal 5, outlined.size, "the outline stays after a click"
    wait_out(7)
    FIXTURE["moves"].drop(2).each { |row, col| lantern(row, col).click }
    assert_selector ".lights__result", text: "Lit in 7 taps."
    assert_no_selector ".lights__lantern:not(.is-lit)"
    assert_empty outlined
    screenshot "arcade/lights-1440-light-won"
    run = @player.arcade_runs.sole
    assert_equal [ "small", 7, true, "lit" ], [ run.variant, run.score, run.won, run.outcome ]

    click_on "Games"
    assert_selector ".arcade__tile[data-game=lights] [data-field=best]", text: "Best 7 taps"
    click_on "Harbor Lights"
    assert_selector ".arcade__sizes [data-variant=small] [data-field=best]", text: "7 taps"
    assert_equal %w[1 0], all(".arcade__outcomes [data-outcome]").map(&:text)
    screenshot "arcade/lights-1440-intro"
    click_on "Games"
    start_lights("Large")
    assert_selector ".lights__lantern", count: 44
    assert_no_selector ".lights__result", text: "Lit"

    go_dark("Large")
    assert_selector ".lights__lantern", count: 44
    dark = evaluate_script("getComputedStyle(document.querySelector('.lights__lantern:not(.is-lit)')).backgroundColor")
    assert_equal "rgb(60, 52, 76)", dark, "dark lanterns use paper-200 in dark mode"
    screenshot "arcade/lights-1440-dark"
  end

  test "taps that turn every lantern dark finish the board as a dark outcome" do
    other = create_user(username: "other")
    other.arcade_runs.create!(game: "lights", variant: "small", score: 6, moves: 6, won: true, outcome: "lit",
                              duration_ms: 60_000, run_id: SecureRandom.uuid)
    visit "/home"
    resize_viewport(1440, 900)
    visit "/map/arcade"
    click_on "Harbor Lights"
    assert_equal %w[1 0], all(".arcade__outcomes [data-outcome]").map(&:text)
    click_on "Play"

    wait_out(5)
    FIXTURE["dark_moves"].each { |row, col| lantern(row, col).click }
    assert_selector ".lights__result", text: "Dark in 5 taps."
    assert_no_selector ".lights__lantern.is-lit"
    lantern(0, 0).click
    assert_selector ".lights__counts dd", text: "5", minimum: 1
    assert_equal "5", first(".lights__counts dd").text, "a finished board takes no more taps"
    screenshot "arcade/lights-1440-dark-outcome"
    run = @player.arcade_runs.sole
    assert_equal [ 5, true, "dark" ], [ run.score, run.won, run.outcome ]

    click_on "Games"
    click_on "Harbor Lights"
    assert_equal %w[1 1], all(".arcade__outcomes [data-outcome]").map(&:text)
  end

  private

  def outlined
    all(".lights__lantern.is-target").map { [ it[:"data-row"].to_i, it[:"data-col"].to_i ] }
  end

  def resize_viewport(width, height)
    chrome = page.evaluate_script("[window.outerWidth - window.innerWidth, window.outerHeight - window.innerHeight]")
    page.current_window.resize_to(width + chrome[0], height + chrome[1])
  end
end

class ArcadeLightsMobileSystemTest < ApplicationSystemTestCase
  setup { Flipper.enable(:fairgrounds) }
  teardown { Flipper.disable(:fairgrounds) }

  include ArcadeLightsSteps

  # Firefox won't shrink a window below 500px, so phones are emulated in Chrome.
  driven_by :selenium, using: :headless_chrome, options: { name: :mobile_chrome } do |options|
    options.add_emulation(device_metrics: { width: MobileViewport::WIDTH, height: MobileViewport::HEIGHT,
                                            pixelRatio: 2, touch: true, mobile: true })
  end

  test "on a phone every lantern fits the board" do
    sign_in_as(create_user(username: "player"))
    open_lights
    assert_fits
    assert evaluate_script(<<~JS), "the top bar covers New board"
      (() => {
        const button = [...document.querySelectorAll(".arcade__game:not([hidden]) button")].find((b) => b.checkVisibility())
        const box = button.getBoundingClientRect()
        return button.contains(document.elementFromPoint(box.left + box.width / 2, box.top + box.height / 2))
      })()
    JS
    lantern(1, 4).click
    screenshot "arcade/lights-390-light"

    go_dark
    page.execute_script("document.querySelector('.arcade-stage').scrollIntoView({ block: 'nearest' })")
    assert_fits
    screenshot "arcade/lights-390-dark"
  end

  private

  def assert_fits
    board, lanterns = evaluate_script(<<~JS)
      [document.querySelector(".arcade-lights").getBoundingClientRect().toJSON(),
       [...document.querySelectorAll(".lights__lantern")].map((l) => l.getBoundingClientRect().toJSON())]
    JS
    assert lanterns.all? { it["left"] >= board["left"] && it["right"] <= board["right"] && it["top"] >= board["top"] && it["bottom"] <= board["bottom"] },
           "a lantern sits outside the board"
    assert_operator lanterns.first["width"], :>=, 32, "lanterns are too small to tap"
    assert board["top"] >= 0 && board["bottom"] <= evaluate_script("window.innerHeight"), "the board is cut off by the screen"
    assert_equal MobileViewport::WIDTH, evaluate_script("document.documentElement.scrollWidth"), "no sideways scroll"
  end
end
