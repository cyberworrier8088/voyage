# frozen_string_literal: true

require "application_system_test_case"
require_relative "../support/arcade_seeds"

# Ways the game could fail in the browser: arcade/market.js drifts from Arcade::Market (the fixture catches
# that), a swap by keyboard, drag or two clicks doesn't reach the engine, a refused swap spends a move,
# input lands mid-animation, the result line or best doesn't update, or the board doesn't fit a phone.
module MarketSteps
  RUNS = JSON.parse(Rails.root.join("test/fixtures/files/arcade/market.json").read)["runs"].index_by { it["name"] }

  # A module script in the page, because a WebDriver script's import() ignores the page's import map.
  LOAD_ENGINE = <<~JS
    const done = arguments[arguments.length - 1]
    if (window.marketEngine) return done(true)
    const script = document.createElement("script")
    script.type = "module"
    script.nonce = document.querySelector("script[nonce]").nonce
    script.textContent = 'import * as engine from "arcade/market"; window.marketEngine = engine'
    script.onerror = () => done(false)
    document.head.append(script)
    const poll = () => window.marketEngine ? done(true) : setTimeout(poll, 50)
    poll()
  JS

  REPLAY = <<~JS
    ((runs) => runs.map(({ draws, moves }) => {
      const { start, apply } = window.marketEngine
      let state = start(draws)
      const shuffles = []
      for (const move of moves) {
        state = apply(state, move)
        if (!state) return null
        if (state.shuffled) shuffles.push(state.moves.length)
      }
      return { score: state.score, won: state.stall > 0, over: state.over, board: state.board, shuffles }
    }))(arguments[0])
  JS

  def engine
    assert_equal true, page.evaluate_async_script(LOAD_ENGINE)
  end

  include ArcadeSeeds

  def self.included(base)
    base.teardown { unseed_arcade }
  end

  # The seed stays on after the block, since each swap's draws are made when the swap reaches the server.
  def with_seed(seed)
    seed_arcade(seed)
    yield
  end

  # Every draw the fixture run makes, in order, as the server would send them.
  def draws_for(run)
    seeding_arcade(run["seed"]) do
      draws = Arcade::Draws.new
      game = Arcade::Market.new(draws)
      run["moves"].each { |move| game.swap(*move) }
      draws.values
    end
  end

  def open_market(seed)
    with_seed(seed) do
      click_on "Market Swap"
      assert_selector ".arcade-market .market__tile", count: 49
      assert eventually { page.evaluate_script("!!sessionStorage.getItem('arcade:market')") }, "the run started"
    end
  end

  def tile(cell) = find("#market-tile-#{cell}")

  def idle
    assert_no_selector ".arcade-market[aria-busy]", wait: 10
  end

  def board_kinds = all(".arcade-market .market__tile", count: 49).map { it["data-kind"].to_i }

  def dark(on)
    page.execute_script(on ? "document.documentElement.dataset.theme = 'dark'" : "delete document.documentElement.dataset.theme")
  end
end

class ArcadeMarketSystemTest < ApplicationSystemTestCase
  include MarketSteps

  setup { Flipper.enable(:fairgrounds) }
  teardown { Flipper.disable(:fairgrounds) }

  setup do
    @player = sign_in_as(create_user(username: "player"))
    visit "/home"
    page.current_window.resize_to(1440, 900)
    visit "/map/arcade"
  end

  test "the browser engine plays the fixture to the same score and board as the server" do
    engine
    results = page.evaluate_script(REPLAY, RUNS.values.map { { "draws" => draws_for(it), "moves" => it["moves"] } })
    RUNS.values.zip(results).each do |run, result|
      assert_equal({ "score" => run["score"], "won" => run["won"], "over" => true, "board" => run["board"].flatten },
                   result.except("shuffles"), run["name"])
    end
    assert_equal [ RUNS["shuffle"]["shuffled_after"] ], results.last["shuffles"]
  end

  test "a lost run and a won run are played by keyboard, drag and clicks and saved as the best" do
    run = RUNS.fetch("loss")
    open_market(run["seed"])
    assert_selector ".market__hud", text: "Target 1,200"
    assert_selector ".market [data-field=moves]", text: "18"

    first, second, *rest = run["moves"]
    keyboard_swap(*first)
    idle
    assert_selector ".market [data-field=moves]", text: "17"

    refused = (0...6).map { [ it, it + 1 ] }.find { |from, to| !swaps?(from, to) }
    tile(refused[0]).click
    tile(refused[1]).click
    idle
    assert_selector ".market [data-field=moves]", text: "17"

    drag(*second)
    idle
    assert_selector ".market [data-field=moves]", text: "16"
    screenshot "arcade/market-1440-light"
    dark(true)
    screenshot "arcade/market-1440-dark"
    dark(false)

    rest.each { |from, to| click_swap(from, to) }
    assert_selector ".market__line", text: "Out of moves at 540."
    assert_equal run["board"].flatten, board_kinds
    assert_selector ".arcade__game[data-game=market] [data-field=best]", text: "540"
    assert_equal [ 540, 18, false ], @player.arcade_runs.sole.then { [ it.score, it.moves, it.won ] }
    screenshot "arcade/market-1440-lost"

    run = RUNS.fetch("win")
    with_seed(run["seed"]) do
      click_on "New game"
      assert eventually { page.evaluate_script("!!sessionStorage.getItem('arcade:market')") }, "the next run started"
    end
    assert_selector ".market [data-field=moves]", text: "18"
    assert_no_selector ".market__line", text: "Out of moves"
    run["moves"].each_with_index do |(from, to), index|
      click_swap(from, to)
      assert_selector ".market__line", text: "Scored 1,410 in 3 moves." if index == 2
    end
    assert_selector ".market__line", text: "Out of moves at 2,010."
    assert_selector ".market__hud", text: "Target 1,500"
    assert_selector ".arcade__game[data-game=market] [data-field=best]", text: "2,010"
    assert_equal [ 2010, 21, true ], @player.arcade_runs.order(:id).last.then { [ it.score, it.moves, it.won ] }

    click_on "Games"
    assert_selector ".arcade__tile[data-game=market] [data-field=best]", text: "Best 2,010"
  end

  private

  def swaps?(from, to)
    engine
    board = board_kinds
    board[from], board[to] = board[to], board[from]
    page.evaluate_script("window.marketEngine.matches(arguments[0]).length > 0", board)
  end

  def keyboard_swap(from, to)
    board = find(".arcade-board.arcade-market")
    cursor = 24
    [ from, to ].each do |cell|
      rows, cols = (cell / 7) - (cursor / 7), (cell % 7) - (cursor % 7)
      keys = [ rows.negative? ? :up : :down ] * rows.abs + [ cols.negative? ? :left : :right ] * cols.abs
      board.send_keys(*keys, :enter)
      cursor = cell
    end
  end

  def drag(from, to)
    page.driver.browser.action.click_and_hold(tile(from).native).move_to(tile(to).native).release.perform
  end

  def click_swap(from, to)
    idle
    tile(from).click
    tile(to).click
  end
end

class ArcadeMarketMobileSystemTest < ApplicationSystemTestCase
  setup { Flipper.enable(:fairgrounds) }
  teardown { Flipper.disable(:fairgrounds) }

  include MarketSteps

  # Firefox won't shrink a window below 500px, so phones are emulated in Chrome.
  driven_by :selenium, using: :headless_chrome, options: { name: :mobile_chrome } do |options|
    options.add_emulation(device_metrics: { width: MobileViewport::WIDTH, height: MobileViewport::HEIGHT,
                                            pixelRatio: 2, touch: true, mobile: true })
  end

  test "on a phone the board fits above the dock and takes a two-tap swap" do
    sign_in_as(create_user(username: "player"))
    visit "/map/arcade"
    run = RUNS.fetch("loss")
    open_market(run["seed"])
    page.execute_script("document.querySelector('.arcade-stage').scrollIntoView({ block: 'nearest' })")

    grid = page.evaluate_script("document.querySelector('.market__grid').getBoundingClientRect().toJSON()")
    stage = page.evaluate_script("document.querySelector('.arcade-stage').getBoundingClientRect().toJSON()")
    assert_operator grid["width"], :>=, 7 * 24, "tiles are at least 24px"
    assert_operator grid["bottom"], :<=, stage["bottom"]
    assert_operator grid["bottom"], :<=, page.evaluate_script("document.querySelector('nav.dock').getBoundingClientRect().top"), "the dock covers the board"
    assert_equal MobileViewport::WIDTH, page.evaluate_script("document.documentElement.scrollWidth"), "no sideways scroll"

    from, to = run["moves"].first
    tile(from).click
    tile(to).click
    assert_selector ".market [data-field=moves]", text: "17"
    idle
    screenshot "arcade/market-390-light"
    dark(true)
    screenshot "arcade/market-390-dark"
  end
end
