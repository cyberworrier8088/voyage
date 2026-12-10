# frozen_string_literal: true

require "application_system_test_case"

class TbhSystemTest < ApplicationSystemTestCase
  HIT_POINT = <<~JS
    (() => {
      const hit = document.querySelector(".map-tbh__hit")
      const box = hit.getBBox()
      const p = new DOMPoint(box.x + box.width * 0.5, box.y + box.height * 0.7).matrixTransform(hit.getScreenCTM())
      return [Math.round(p.x), Math.round(p.y), document.elementFromPoint(p.x, p.y)?.closest("a")?.className?.baseVal]
    })()
  JS

  setup do
    @clicker = sign_in_as(create_user(username: "clicker"))
  end

  test "clicking the islet opens the clicker, and clicks buy a plush" do
    visit "/home"
    assert_selector ".overview--explored"

    x, y, hit = page.evaluate_script(HIT_POINT)
    assert_equal "map-tbh", hit, "the islet is covered at its click point"
    page.driver.browser.action.move_to_location(x, y).click.perform

    assert_current_path "/map/tbh"
    assert_selector ".map-panel[data-region=tbh]", text: "The tbh islet"
    assert_selector ".tbh-spot", visible: :visible
    assert_equal WorldMap::TBH_FRAME, page.evaluate_script("document.querySelector('.overview__stage-svg').getAttribute('viewBox')")
    assert_selector ".tbh-spot__bank", text: "0"
    screenshot "tbh-islet"

    click_on "upgrades"
    assert_selector ".tbh-shop__empty", visible: :visible, text: "Own 1 tbh plush or click the tbh 100 times in total"
    click_on "shop"

    creature = find(".tbh-spot__creature")
    15.times { creature.click }
    assert_selector ".tbh-spot__bank", text: "15"
    assert_selector ".tbh-burst"
    screenshot "tbh-clicked"

    within(".tbh-shop__row[data-producer=plush]") { find(".tbh-shop__buy:not([disabled])").click }
    assert_selector ".tbh-shop__row[data-producer=plush] [data-field=owned]", text: "1"
    assert_selector ".tbh-shop__row[data-producer=plush] [data-field=cost]", text: "18"
    assert_selector ".tbh-spot__rate", text: "0.1 per second"
    screenshot "tbh-bought"

    page.execute_script(<<~JS)
      window.__realFetch = window.fetch
      window.fetch = async (url, init) => url.includes("buy") ? new Response("", { status: 429 }) : window.__realFetch(url, init)
    JS
    within(".tbh-shop__row[data-producer=plush]") { find(".tbh-shop__buy").execute_script("this.disabled = false; this.click()") }
    assert_selector ".tbh-spot__away", text: "That didn't go through."
    page.execute_script("window.fetch = window.__realFetch")
    within(".tbh-shop__row[data-producer=plush]") { find(".tbh-shop__buy").execute_script("this.disabled = false; this.click()") }
    assert_selector ".tbh-spot__away", text: "You don't have enough tbhs for that yet."
    screenshot "tbh-buy-refused"

    click_on "upgrades"
    assert_selector ".tbh-shop__row[data-upgrade=plush_1]", visible: :visible, text: "tbh plush (polished)"
    assert_no_selector ".tbh-shop__row[data-producer=plush]", visible: :visible
    screenshot "tbh-upgrades"

    click_on "top collectors"
    assert_selector ".tbh-board__row.is-me", text: "@clicker", wait: 10
    assert_selector ".tbh-board__me", text: "You're ranked #1"
    screenshot "tbh-board"
    game = @clicker.tbh_game.reload
    assert_equal 1, game.owned("plush")
    assert_equal 15, game.manual_clicks
    assert_operator game.lifetime, :>=, 15, "15 clicks plus whatever the plush made meanwhile"

    within(".map-panel[data-region=tbh]") { click_on "Map" }
    assert_current_path "/home"
    assert_no_selector ".tbh-spot", visible: :visible
  end
end
