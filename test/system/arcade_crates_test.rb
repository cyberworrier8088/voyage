# frozen_string_literal: true

require "application_system_test_case"
require_relative "../support/arcade_seeds"

# Ways it could fail: the deal ignores the server's draws, a key is lost or applied twice while the next crate
# is on its way, a cleared row isn't counted, the game doesn't end when a crate can't enter, the server refuses
# a real run, the best doesn't reach the
# game view and the tile, the canvas keeps light colours in dark mode, or the touch keys are hidden, take focus
# from the board, or sit under the panel or the dock.
module CratesSteps
  SEED = 12_345
  # Every crate is hard-dropped, so gravity between keys can't change where it lands.
  CLEARS_THREE_ROWS = [
    %i[left left space], %i[left left space], %i[right right space], %i[left space], %i[left left space],
    %i[left left left space], %i[up up right right right space], %i[up right right space],
    %i[up up up right space], %i[up up right space], %i[right space], %i[left left left space],
    %i[left left left space], %i[up left space], %i[up up up right right right right space]
  ].freeze

  include ArcadeSeeds

  def self.included(base)
    base.setup { seed_arcade(SEED) }
    base.teardown { unseed_arcade }
  end

  def open_crates
    visit "/map/arcade"
    click_on "Crate Hold"
    click_on "Play"
    assert_selector ".arcade-crates .crates__side [data-field=rows]", text: "0"
    assert_selector ".arcade-crates:focus"
    find(".arcade-crates")
  end

  def drop_until_full(press)
    30.times do
      break if page.has_selector?(".crates__end", text: "The hold's full.", wait: 0)
      press.call
    end
    assert_selector ".crates__end", text: "The hold's full."
  end

  def dark_theme
    page.execute_script("document.documentElement.dataset.theme = 'dark'")
  end

  def rect(selector)
    page.evaluate_script("document.querySelector(#{selector.to_json}).getBoundingClientRect().toJSON()")
  end

  def board_focused?
    page.evaluate_script("document.activeElement.matches('.arcade-crates')")
  end
end

class ArcadeCratesSystemTest < ApplicationSystemTestCase
  include CratesSteps

  setup { Flipper.enable(:fairgrounds) }
  teardown { Flipper.disable(:fairgrounds) }

  setup do
    @player = sign_in_as(create_user(username: "player"))
  end

  test "a keyboard run clears rows, fills the hold and saves the best" do
    visit "/home"
    chrome = page.evaluate_script("[window.outerWidth - window.innerWidth, window.outerHeight - window.innerHeight]")
    page.current_window.resize_to(1440 + chrome[0], 900 + chrome[1])
    board = open_crates
    assert_no_selector ".crates__keys button", visible: :visible

    # The keys go faster than the server deals crates, so some wait for the next one.
    CLEARS_THREE_ROWS.each { |keys| board.send_keys(*keys) }
    assert_selector ".crates__side [data-field=rows]", text: "3"
    screenshot "arcade/crates-1440-light"

    # ArcadePlay refuses moves faster than Arcade::Crates::MIN_MOVE_MS each, and scripted keys are faster.
    sleep 1.5
    drop_until_full(-> { board.send_keys(:space) })
    assert_selector ".crates__end", text: "Cleared 3 rows."
    assert_selector ".arcade__game[data-game=crates] [data-field=best]", visible: :all, text: "3 rows"
    run = @player.arcade_runs.sole
    assert_equal [ "crates", 3, false ], [ run.game, run.score, run.won ]

    dark_theme
    screenshot "arcade/crates-1440-dark"

    click_on "Games"
    assert_selector ".arcade__tile[data-game=crates] [data-field=best]", text: "Best 3 rows"
  end
end

class ArcadeCratesMobileSystemTest < ApplicationSystemTestCase
  setup { Flipper.enable(:fairgrounds) }
  teardown { Flipper.disable(:fairgrounds) }

  include CratesSteps

  driven_by :selenium, using: :headless_chrome, options: { name: :mobile_chrome } do |options|
    options.add_emulation(device_metrics: { width: MobileViewport::WIDTH, height: MobileViewport::HEIGHT,
                                            pixelRatio: 2, touch: true, mobile: true })
  end

  test "on a phone the touch keys play the game above the dock" do
    @player = sign_in_as(create_user(username: "player"))
    open_crates
    page.execute_script("document.querySelector('.arcade-stage').scrollIntoView({ block: 'nearest' })")
    keys = rect(".crates__keys")
    assert_operator keys["bottom"], :<=, rect(".arcade-stage")["bottom"]
    assert_operator keys["bottom"], :<=, rect(".dock")["top"]
    assert_operator keys["width"], :<=, rect(".arcade-crates")["width"]

    %w[Left Turn Right Drop].each { |label| find_button(label).click }
    assert board_focused?, "a touch key leaves focus on the board"
    find_button("Drop").click
    screenshot "arcade/crates-390-light"

    drop_until_full(-> { find_button("Drop").click })
    assert_selector ".crates__end", text: "Cleared 0 rows."
    assert_selector ".arcade__game[data-game=crates] [data-field=best]", visible: :all, text: "0 rows"
    assert_equal 0, @player.arcade_runs.sole.score

    dark_theme
    screenshot "arcade/crates-390-dark"
  end
end
