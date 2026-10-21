# frozen_string_literal: true

require "application_system_test_case"

class MapRegionClickTest < ApplicationSystemTestCase
  POINT_IN_REGION = <<~JS
    const link = document.querySelector("a.map-region:not(.map-region--locked)")
    const polygon = link.querySelector("polygon")
    const box = polygon.getBBox()
    const matrix = polygon.getScreenCTM()
    for (let fy = 0.3; fy <= 0.7; fy += 0.05) {
      for (let fx = 0.3; fx <= 0.7; fx += 0.05) {
        const local = new DOMPoint(box.x + box.width * fx, box.y + box.height * fy)
        if (!polygon.isPointInFill(local)) continue
        const p = local.matrixTransform(matrix)
        if (link.contains(document.elementFromPoint(p.x, p.y))) return [Math.round(p.x), Math.round(p.y)]
      }
    }
    const probe = new DOMPoint(box.x + box.width / 2, box.y + box.height / 2).matrixTransform(matrix)
    const hit = document.elementFromPoint(probe.x, probe.y)
    return ["miss", hit && (hit.outerHTML.slice(0, 160))]
  JS

  setup do
    @campaign = create_published_campaign(region_id: 1, title: "Quicksand Island")
    sign_in_as create_user(username: "bramric")
    page.driver.browser.manage.window.resize_to(1280, 800)
  end

  teardown do
    page.driver.browser.manage.window.resize_to(1400, 1100)
  end

  test "hovering a region lights it up and clicking it opens the campaign panel" do
    visit "/home"
    assert_selector "a.map-region"

    point = page.evaluate_script("(() => { #{POINT_IN_REGION} })()")
    assert_kind_of Integer, point.first, "no clickable point on the region: #{point.inspect}"

    mouse = page.driver.browser.action
    mouse.move_to_location(*point).perform
    assert_selector "a.map-region:hover"
    screenshot "map-region-hover"

    assert_includes art_filter, "drop-shadow"

    mouse.click.perform
    assert_selector ".map-panel", visible: :visible
    assert_match(%r{/map/#{@campaign.region_id}\z}, current_url)
    assert_selector ".map-panel h2", text: "Quicksand Island"
    assert_no_selector ".map-panel h3", text: "Quicksand Island"
    mouse.move_to_location(*point).perform
    assert_selector ".overview--region"
    page.document.synchronize { raise Capybara::ExpectationNotMet, art_filter if art_filter.include?("drop-shadow") }
    sleep 0.6
    view_box = page.evaluate_script("document.querySelector('.overview__stage-svg').getAttribute('viewBox')")
    focused_point = page.evaluate_script("(() => { #{POINT_IN_REGION} })()")
    assert_kind_of Integer, focused_point.first, "no clickable point on the focused region: #{focused_point.inspect}"
    mouse.move_to_location(*focused_point).click.perform
    sleep 0.6
    assert_equal view_box, page.evaluate_script("document.querySelector('.overview__stage-svg').getAttribute('viewBox')"),
      "clicking the focused region moved the camera"

    gap = page.evaluate_script(<<~JS)
      document.querySelector('.emote-bar').getBoundingClientRect().left -
        document.querySelector('.map-panel .map-panel__card').getBoundingClientRect().right
    JS
    assert_operator gap, :>=, 0, "the campaign panel overlaps the emote bar"
    click_on "Start campaign"
    assert_no_button "Start campaign"
    screenshot "map-region-started"
  end

  private

  def art_filter
    page.evaluate_script("getComputedStyle(document.querySelector('a.map-region:not(.map-region--locked) .map-art')).filter")
  end
end
