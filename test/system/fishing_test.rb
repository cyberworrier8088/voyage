# frozen_string_literal: true

require "application_system_test_case"

class FishingSystemTest < ApplicationSystemTestCase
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
    # A fish with no difficulty never moves, so it sits at the bottom inside the resting bar.
    page.execute_script(<<~JS)
      const fishing = window.Stimulus.getControllerForElementAndIdentifier(document.querySelector(".overview"), "fishing")
      Object.assign(fishing.game, { difficulty: 0, motion: 0, floaterSinker: 0, fishSpeed: 0, fishTarget: -1 })
    JS
    sleep 2
    screenshot "fishing-reel"

    assert_selector ".fishing__result", visible: :visible, wait: 10
    assert_selector ".fishing__result-tags", text: "Perfect"
    assert_selector ".fishing__record.is-caught", count: 1
    screenshot "fishing-caught"

    fish = @angler.fish_catches.sole
    assert fish.perfect
    assert_selector ".fishing__result-name", text: fish.fish.name

    click_on "Back to the map"
    assert_current_path "/home"
    assert_no_selector ".fishing-spot", visible: :visible
    sleep 1
    assert_equal map_top, page.evaluate_script(MAP_TOP), "the map returns to where it started"
  end

  test "the jetty address opens zoomed in on the islet" do
    visit "/map/fishing"
    assert_selector ".map-panel[data-region=fishing]", text: "The jetty"
    assert_selector ".fishing-spot", visible: :visible
    screenshot "fishing-address"

    page.driver.browser.action.send_keys(:escape).perform
    assert_current_path "/home"
  end
end
