require "application_system_test_case"

class IslandViewTest < ApplicationSystemTestCase
  setup do
    Flipper.enable(:island_view)
    @campaign = create_published_campaign(region_id: 1)
    sign_in_as create_user(username: "bramric")
    page.driver.browser.manage.window.resize_to(1280, 800)
  end

  test "with the island_view flag off a region opens on the flat map" do
    Flipper.disable(:island_view)
    visit "/map/#{@campaign.region_id}"
    assert_selector ".map-trail-frame:not([hidden])", wait: 10
    assert_no_selector ".island-view", visible: :all
    assert_no_selector ".overview[data-island-view]"
    screenshot "island-view-flag-off"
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

    step = find(".map-trail-frame[data-region='1'] .map-trail__node[data-trail-index='#{@campaign.steps.first.id}']")
    step.click
    assert_equal "true", step["aria-pressed"]
    assert_selector ".map-panel[data-region='1'] .campaign-route__stop[aria-pressed='true']"

    send_keys :escape
    assert_no_selector ".campaign-route__stop[aria-pressed='true']"
    assert_selector ".island-view.island-view--on"
    send_keys :escape
    assert_no_selector ".island-view.island-view--on"
    assert_no_selector ".overview[data-island-view]"
    assert_selector ".map-cursor--self", visible: :all
  end

  test "a locked region keeps the flat map" do
    visit "/map/3"
    assert_selector ".map-panel[data-region='3']", visible: :visible
    sleep 2
    assert_no_selector ".island-view.island-view--on"
    screenshot "island-view-locked"
  end

  test "the panel leaves every trail stop uncovered and Cecil out of the way" do
    [ [ 1024, 768 ], [ 1280, 720 ], [ 1440, 900 ] ].each do |width, height|
      page.driver.browser.manage.window.resize_to(width, height)
      visit "/map/#{@campaign.region_id}"
      assert_selector ".island-view.island-view--on", wait: 30
      sleep 2
      covered = page.evaluate_script(<<~JS)
        (() => {
          const panel = document.querySelector(".map-panel[data-region='1'] .map-panel__card").getBoundingClientRect()
          return [...document.querySelectorAll(".map-trail-frame[data-region='1'] .map-trail__node")].filter((node) => {
            const r = node.getBoundingClientRect(), x = r.left + r.width / 2, y = r.top + r.height / 2
            const hit = document.elementFromPoint(x, y)
            return !(hit === node || node.contains(hit))
          }).map((node) => node.dataset.trailIndex)
        })()
      JS
      assert_empty covered, "trail stops covered at #{width}x#{height}"
      assert_equal "hidden", page.evaluate_script("getComputedStyle(document.querySelector('.cecil')).visibility")
      screenshot "island-view-fit-#{width}"
    end
  end

  test "the turn buttons rotate the island and a trail stop walks the voyager to it" do
    visit "/map/#{@campaign.region_id}"
    assert_selector ".island-view.island-view--on", wait: 30
    sleep 2
    node = find(".map-trail-frame[data-region='1'] .map-trail__node[data-trail-index='finish']")
    before = node.rect
    2.times { find("button[aria-label='Turn right']").click }
    assert eventually { (node.rect.x - before.x).abs > 10 || (node.rect.y - before.y).abs > 10 }, "turn buttons didn't rotate"

    node.click
    assert_selector ".island-view__marker:not([hidden])"
    assert eventually(timeout: 15) { node[:class].include?("map-trail__node--here") }, "voyager didn't reach the finish"
    assert_selector ".map-panel[data-region='1'] .campaign-scene__reward.is-flashing"
    screenshot "island-view-walked-to-finish"
  end

  test "starting a campaign keeps the 3D scene running" do
    visit "/map/#{@campaign.region_id}"
    assert_selector ".island-view.island-view--on", wait: 30
    page.execute_script("document.querySelector('.island-view__canvas').dataset.kept = '1'")
    click_on "Start campaign"
    assert_no_button "Start campaign"
    assert_selector ".island-view.island-view--on"
    assert_selector ".island-view__canvas[data-kept='1']"
    assert_selector ".overview[data-island-view]"
    sleep 2
    screenshot "island-view-after-start"
  end

  test "a tablet in portrait gets the flat map with the panel below and no journal button" do
    page.driver.browser.manage.window.resize_to(768, 1024)
    visit "/map/#{@campaign.region_id}"
    assert_selector ".map-panel[data-region='1']", visible: :visible
    sleep 2
    assert_no_selector ".island-view.island-view--on"
    assert_no_selector ".journal-open", visible: :visible
    screenshot "island-view-tablet-portrait"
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
