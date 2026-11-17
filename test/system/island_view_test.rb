require "application_system_test_case"

class IslandViewTest < ApplicationSystemTestCase
  setup do
    @campaign = create_published_campaign(region_id: 1)
    sign_in_as create_user(username: "bramric")
    page.driver.browser.manage.window.resize_to(1280, 800)
  end

  test "a region opens as a 3D island over the map and closes back to it" do
    visit "/map/#{@campaign.region_id}"
    assert_selector ".island-view.island-view--on", wait: 30
    assert_selector ".overview[data-island-view]"
    assert_no_selector ".map-cursor--self", visible: :all
    assert_equal "hidden", page.evaluate_script(
      "getComputedStyle(document.querySelector('.map-walk[data-walk-region-value=\"1\"] .map-walk__sprite')).visibility")
    sleep 3
    screenshot "island-view-region"

    node = find(".map-trail-frame[data-region='1'] .map-trail__node[data-trail-index='finish']")
    before = node.rect
    send_keys :right, :right, :right, :right
    assert eventually { (node.rect.x - before.x).abs > 20 || (node.rect.y - before.y).abs > 20 }, "trail stop didn't follow the rotation"
    sleep 1
    screenshot "island-view-rotated"

    node.click
    assert_equal "true", node["aria-pressed"]
    assert_selector ".map-panel[data-region='1'] .campaign-steps__item--open"

    send_keys :escape
    assert_no_selector ".campaign-steps__item--open"
    assert_selector ".island-view.island-view--on"
    send_keys :escape
    assert_no_selector ".island-view.island-view--on"
    assert_no_selector ".overview[data-island-view]"
    assert_selector ".map-cursor--self", visible: :all
  end

  test "a locked region opens in 3D too" do
    visit "/map/3"
    assert_selector ".map-panel[data-region='3']", visible: :visible
    assert_selector ".island-view.island-view--on", wait: 30
    sleep 3
    screenshot "island-view-locked"
  end

  test "a phone-width screen keeps the flat map and its walker" do
    page.driver.browser.manage.window.resize_to(MobileViewport::WIDTH, MobileViewport::HEIGHT)
    visit "/map/#{@campaign.region_id}"
    assert_selector ".map-panel[data-region='1']", visible: :visible
    sleep 2
    assert_no_selector ".island-view.island-view--on"
    assert_equal "visible", page.evaluate_script(
      "getComputedStyle(document.querySelector('.map-walk[data-walk-region-value=\"1\"] .map-walk__sprite')).visibility")
    screenshot "island-view-phone-fallback"
  end
end
