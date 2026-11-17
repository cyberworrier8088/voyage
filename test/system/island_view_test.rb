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
    assert_equal "hidden", page.evaluate_script(
      "getComputedStyle(document.querySelector('.map-walk[data-walk-region-value=\"1\"] .map-walk__sprite')).visibility")
    sleep 3
    screenshot "island-view-region"

    send_keys :escape
    assert_no_selector ".island-view.island-view--on"
    assert_no_selector ".overview[data-island-view]"
  end
end
