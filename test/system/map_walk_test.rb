# frozen_string_literal: true

require "application_system_test_case"

class MapWalkTest < ApplicationSystemTestCase
  CLICK_MAP = <<~JS
    const [x, y] = arguments
    const svg = document.querySelector(".overview__stage-svg")
    const point = new DOMPoint(x, y).matrixTransform(svg.getScreenCTM())
    const ground = document.querySelector(".map-walk--active .map-walk__ground")
    ground.dispatchEvent(new MouseEvent("click", { bubbles: true, cancelable: true, clientX: point.x, clientY: point.y }))
  JS

  setup do
    @user = create_user(username: "bramric")
    sign_in_as @user
  end

  test "an island without a campaign opens and the voyager walks where you click" do
    visit "/map/2"
    assert_text "There's no campaign on this island yet"
    assert_selector ".map-walk--active .map-walk__sprite[visibility='visible']", visible: :all
    walk = find(".map-walk--active", visible: :all)
    start = walk["data-walk-x"].to_f

    target = WorldMap.start_point(WorldMap::STATES[1])
    target = [ target[0] + 60, target[1] ]
    page.execute_script(CLICK_MAP, *target)
    assert_selector ".map-walk--active .map-walk__sprite--walking", visible: :all
    assert_no_selector ".map-walk--active .map-walk__sprite--walking", visible: :all, wait: 5
    walk = find(".map-walk--active", visible: :all)
    assert_in_delta target[0], walk["data-walk-x"].to_f, 2
    assert_in_delta target[1], walk["data-walk-y"].to_f, 2
    assert_equal "east", walk["data-walk-facing"]
    assert_not_equal start, walk["data-walk-x"].to_f
    screenshot "map-walk-empty-island"
  end

  test "a voyager parked on a campaign step off the ground can still walk" do
    campaign = create_published_campaign(region_id: 5)
    CampaignEnrollment.start!(user: @user, campaign: campaign)
    visit "/map/5"
    walk = find(".map-walk--active", visible: :all)
    assert_equal "east", walk["data-walk-facing"]

    target = WorldMap.start_point(WorldMap::STATES[4])
    page.execute_script(CLICK_MAP, *target)
    assert_selector ".map-walk--active .map-walk__sprite--walking", visible: :all
    assert_no_selector ".map-walk--active .map-walk__sprite--walking", visible: :all, wait: 10
    walk = find(".map-walk--active", visible: :all)
    assert_in_delta target[0], walk["data-walk-x"].to_f, 2
    assert_in_delta target[1], walk["data-walk-y"].to_f, 2
    screenshot "map-walk-from-step"
  end

  test "clicks on an obstacle are ignored and the voyager is drawn behind it" do
    create_published_campaign(region_id: 1)
    visit "/map/1"
    walk = find(".map-walk--active", visible: :all)
    before = [ walk["data-walk-x"], walk["data-walk-y"] ]

    terrain = WorldMap.terrain(WorldMap::STATES[0])
    tree = terrain["obstacles"].first
    footprint = tree.fetch("footprint", tree["silhouette"])
    inside = [ footprint.sum(&:first) / footprint.size.to_f, footprint.sum(&:last) / footprint.size.to_f ]
    page.execute_script(CLICK_MAP, *inside)
    assert_no_selector ".map-walk--active .map-walk__sprite--walking", visible: :all
    assert_equal before, [ walk["data-walk-x"], walk["data-walk-y"] ]

    behind = [ inside[0], footprint.map(&:last).min - 5 ]
    page.execute_script(CLICK_MAP, *behind)
    assert_no_selector ".map-walk--active .map-walk__sprite--walking", visible: :all, wait: 5
    walk = find(".map-walk--active", visible: :all)
    assert walk["data-walk-y"].to_f < tree["base"]
    occluder = find(".map-walk--active .map-walk__occluder[data-base='#{tree["base"]}']", visible: :all)
    assert_equal "visible", occluder["visibility"]
    screenshot "map-walk-behind-obstacle"
  end
end
