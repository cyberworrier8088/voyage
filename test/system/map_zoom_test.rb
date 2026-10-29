require "application_system_test_case"

class MapZoomTest < ApplicationSystemTestCase
  setup do
    @campaign = create_published_campaign(region_id: 1)
    @user = create_user(username: "bramric")
    sign_in_as @user
    page.driver.browser.manage.window.resize_to(1280, 800)
  end

  teardown do
    page.driver.browser.manage.window.resize_to(1400, 1100)
  end

  test "a region zooms in with its panel and reactions, and Escape walks back out" do
    visit "/map/#{@campaign.region_id}"
    assert_selector ".map-panel", visible: :visible
    assert_selector ".emote-bar", visible: :visible
    assert_selector "svg.overview__stage-svg:not([viewBox='#{WorldMap::VIEW_BOX}'])"
    assert_no_selector ".map-panel__close"

    send_keys :escape
    assert_no_selector ".map-panel", visible: :visible
    assert_equal "/home", URI(current_url).request_uri
    assert_equal WorldMap::VIEW_BOX, page.evaluate_script("document.querySelector('.overview__stage-svg').getAttribute('viewBox')")
    assert_selector "image.map-art", count: WorldMap::STATES.size + 1, visible: :all
    screenshot "map-art"

    page.execute_script("document.querySelector('a.map-region:not(.map-region--locked)').dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true }))")
    assert_selector ".map-panel", visible: :visible
    assert_match(%r{/map/1\z}, current_url)
    send_keys :escape
    assert_no_selector ".map-panel", visible: :visible
    send_keys :escape
    assert_selector ".overview--explored"
    assert_selector ".emote-bar", visible: :visible
  end

  test "clicking a campaign tree node opens that step's details next to the tree" do
    visit "/map/#{@campaign.region_id}"
    node = find(".campaign-tree__node", match: :first)
    node.click
    assert_selector ".campaign-steps__item--open .campaign-steps__detail", visible: :visible
    assert_equal "true", node["aria-pressed"]

    tree = find(".campaign-panel__tree").rect
    info = find(".campaign-panel__info").rect
    assert_operator tree.x, :>=, info.x + info.width
    assert_operator tree.y + tree.height, :<=, page.evaluate_script("window.innerHeight")
    screenshot "campaign-panel-columns"
  end
end
