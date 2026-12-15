# frozen_string_literal: true

require "application_system_test_case"
require_relative "../support/fishing_hooks"

class FishingSystemTest < ApplicationSystemTestCase
  include FishingHooks

  HIT_POINT = <<~JS
    (() => {
      const hit = document.querySelector(".map-fishing__hit")
      const box = hit.getBBox()
      const p = new DOMPoint(box.x + box.width * 0.55, box.y + box.height * 0.3).matrixTransform(hit.getScreenCTM())
      return [Math.round(p.x), Math.round(p.y), document.elementFromPoint(p.x, p.y)?.closest("a")?.className?.baseVal]
    })()
  JS

  MAP_TOP = "Math.round(document.querySelector('.overview__stage-svg').getBoundingClientRect().top)"

  setup do
    @angler = sign_in_as(create_user(username: "angler"))
  end

  test "clicking the jetty islet zooms in on it, and a reel-in catches a fish" do
    # A fish with no difficulty sinks into the resting bar, so the reel-in needs no presses.
    hooking(Fish.find("sardine").with(difficulty: 0), seed: 1) { reel_in_a_calm_fish }
  end

  test "the browser and the server play the same reel-in from a seed and button ticks" do
    visit "/home"
    games = Fish.all.flat_map do |fish|
      Array.new(6) { |i| { difficulty: fish.difficulty, motion: fish.motion, seed: 1 + fish.key.sum * 97 + i * 7919 } }
    end
    played = page.evaluate_async_script(<<~JS, games)
      const [games, done] = arguments
      const { imports } = JSON.parse(document.querySelector("script[type=importmap]").textContent)
      import(imports.fishing_reel).then(({ createReel, stepReel, BAR_HEIGHT }) => {
        done(games.map(({ difficulty, motion, seed }, i) => {
          const g = createReel({ difficulty, motion, seed })
          const toggles = []
          let holding = false, outcome = null
          while (!outcome && g.ticks < 10800) {
            const wanted = i % 2 ? g.fishPos < g.barPos + BAR_HEIGHT / 2 : (g.ticks % 37) < 18
            if (wanted !== holding) { holding = wanted; toggles.push(g.ticks) }
            outcome = stepReel(g, holding)
          }
          return { toggles, outcome, perfect: g.perfect, shrinks: g.shrinks, ticks: g.ticks }
        }))
      }, (error) => done(String(error)))
    JS
    assert_kind_of Array, played, played

    assert_includes played.map { |game| game["outcome"] }, "caught"
    assert_includes played.map { |game| game["outcome"] }, "escaped"
    games.zip(played).each do |game, browser|
      server = FishingReel.new(**game).play(browser["toggles"], max_ticks: 10_800)
      assert_equal [ browser["outcome"], browser["perfect"], browser["shrinks"], browser["ticks"] ],
                   [ server.outcome.to_s, server.perfect, server.shrinks, server.ticks ], "diverged on #{game.inspect}"
    end
    File.write(Rails.root.join("tmp/fishing-parity.json"), JSON.pretty_generate(played.map { |g| g.except("toggles") }))
  end

  test "a reel-in played with button presses keeps the catch the browser showed" do
    # With seed 21 this sardine slips out of the bar at times but is always caught by following it.
    hooking(Fish.find("sardine"), seed: 21) do
      visit "/map/fishing"
      assert_text "Hold to charge, let go to cast."
      stage = find(".fishing-spot__water")
      mouse = page.driver.browser.action
      mouse.move_to(stage.native, 0, 0).click_and_hold.perform
      sleep 0.5
      mouse.release.perform
      assert_selector ".fishing__alert", visible: :visible, wait: FishingController::BITE_MS.max / 1000 + 2
      mouse.move_to(stage.native, 0, 0).click.perform
      assert_selector ".fishing__reel", visible: :visible

      page.execute_script(<<~JS)
        const fishing = window.Stimulus.getControllerForElementAndIdentifier(document.querySelector(".overview"), "fishing")
        const follow = () => {
          const g = fishing.game
          if (fishing.state !== "reeling") return
          fishing.holding = g.fishPos < g.barPos + 68
          requestAnimationFrame(follow)
        }
        window.fishingGame = fishing.game
        follow()
      JS

      assert_selector ".fishing__result", visible: :visible, wait: 30
      screenshot "fishing-pressed-catch"
      browser = page.evaluate_script("({ perfect: window.fishingGame.perfect, toggles: window.fishingGame.toggles.length })")
      fish = @angler.fish_catches.sole
      assert_operator browser["toggles"], :>, 1
      assert_equal browser["perfect"], fish.perfect
      assert_selector ".fishing__result-weight", text: fish.weight_grams.to_s
    end
  end

  test "the fish log counts catches, and the tenth catch unlocks a rod for deep water" do
    { "anchovy" => 2, "herring" => 1, "sardine" => 5, "blobfish" => 1 }.each do |key, count|
      count.times { @angler.fish_catches.create!(species: key, weight_grams: 1_200, cast_id: SecureRandom.uuid) }
    end
    visit "/map/fishing"
    assert_selector ".fishing__total", text: "9 fish"
    assert_selector "[data-fishing-target=caught]", text: "4"
    assert_selector "#fish-zone-panel-shallow .fishing__tile", count: Fish.in("shallow").size
    assert_selector "option[value=long][disabled]", text: "Long Rod (Catch 10 fish)", visible: :all

    find("#fish-tile-anchovy").click
    within("#fish-anchovy") do
      assert_selector ".fishing__detail-name", text: "Anchovy"
      assert_selector "[data-field=count]", text: "2"
    end
    screenshot "fish-log/light"

    hooking(Fish.find("sardine").with(difficulty: 0), seed: 1) { reel_in }
    assert_text "Long Rod unlocked. Hold to cast again."
    assert_selector ".fishing__total", text: "10 fish"
    assert_selector "#fish-sardine [data-field=count]", text: "6", visible: :all

    find("select[name=rod]").select("Long Rod")
    assert_selector "[data-fishing-target=rodEffect]", text: FishingGear.rod("long").effect
    assert_equal "long", @angler.reload.fishing_rod

    find("#fish-zone-tab-deep").click
    assert_selector "#fish-zone-panel-deep .fishing__tile:not(.is-caught)", count: Fish.in("deep").size - 1, visible: :all
    within("#fish-blobfish") { assert_selector ".fishing__detail-name", text: "Blobfish" }
    execute_script("document.querySelector('.fishing__credit').scrollIntoView({ block: 'center' })")
    assert_selector ".fishing__credit", text: "PixelCampGames"
    screenshot "fish-log/deep"

    execute_script("document.cookie = 'theme=dark; path=/'")
    refresh
    assert_selector "#fish-zone-tab-deep[aria-selected=true]"
    screenshot "fish-log/dark"

    page.driver.browser.manage.window.resize_to(390, 844)
    refresh
    assert_selector ".map-panel[data-region=fishing]", text: "Fish log"
    screenshot "fish-log/mobile"
  end

  private

  def reel_in
    stage = find(".fishing-spot__water")
    mouse = page.driver.browser.action
    mouse.move_to(stage.native, 0, 0).click_and_hold.perform
    sleep 0.5
    mouse.release.perform
    assert_selector ".fishing__alert", visible: :visible, wait: FishingController::BITE_MS.max / 1000 + 2
    mouse.move_to(stage.native, 0, 0).click.perform
    assert_selector ".fishing__result", visible: :visible, wait: 10
  end

  def reel_in_a_calm_fish
    visit "/home"
    assert_selector ".overview--explored"

    map_top = page.evaluate_script(MAP_TOP)
    x, y, hit = page.evaluate_script(HIT_POINT)
    assert_equal "map-fishing", hit, "the islet is covered at its click point"
    mouse = page.driver.browser.action
    mouse.move_to_location(x, y).perform
    assert_includes page.evaluate_script("getComputedStyle(document.querySelector('.map-fishing .map-islets')).filter"), "drop-shadow"
    screenshot "fishing-islet-hover"
    mouse.click.perform

    assert_current_path "/map/fishing"
    assert_selector ".map-panel[data-region=fishing]", text: "The jetty"
    assert_selector ".fishing-spot", visible: :visible
    assert_equal WorldMap::FISHING_FRAME, page.evaluate_script("document.querySelector('.overview__stage-svg').getAttribute('viewBox')")
    assert_text "Hold to charge, let go to cast."

    stage = find(".fishing-spot__water")
    mouse.move_to(stage.native, 0, 0).click_and_hold.perform
    assert_selector ".fishing__power", visible: :visible
    sleep 0.5
    mouse.release.perform
    assert_text "Waiting for a bite"
    assert_selector ".fishing__bobber", visible: :visible
    screenshot "fishing-waiting"

    # The bite window is 800 ms, too short to fit a screenshot before the click.
    assert_selector ".fishing__alert", visible: :visible, wait: FishingController::BITE_MS.max / 1000 + 2
    mouse.move_to(stage.native, 0, 0).click.perform

    assert_selector ".fishing__reel", visible: :visible
    assert_text "Hold to move the green bar up, and keep the fish inside it to reel it in!"
    sleep 2
    screenshot "fishing-reel"

    assert_selector ".fishing__result", visible: :visible, wait: 10
    assert_selector ".fishing__result-tags", text: "Perfect"
    assert_selector ".fishing__tile.is-caught", count: 1
    screenshot "fishing-caught"

    fish = @angler.fish_catches.sole
    assert fish.perfect
    assert_selector ".fishing__result-name", text: fish.fish.name

    within(".map-panel[data-region=fishing]") { click_on "Map" }
    assert_current_path "/home"
    assert_no_selector ".fishing-spot", visible: :visible
    sleep 1
    assert_equal map_top, page.evaluate_script(MAP_TOP), "the map returns to where it started"
  end
end
