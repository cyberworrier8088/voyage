require "application_system_test_case"

class MapZoomTest < ApplicationSystemTestCase
  setup do
    @campaign = create_published_campaign(region_id: 1)
    @user = create_user(username: "bramric")
    sign_in_as @user
    page.driver.browser.manage.window.resize_to(1280, 800)
  end

  test "a region zooms in with its panel and reactions, and Escape walks back out" do
    visit "/map/#{@campaign.region_id}"
    assert_selector ".map-panel", visible: :visible
    assert_selector ".emote-bar", visible: :visible
    assert_selector "svg.overview__stage-svg[viewBox^='150.53']"
    assert_no_selector ".map-panel__close"

    send_keys :escape
    assert_no_selector ".map-panel", visible: :visible
    assert_selector "button", text: "Leave the map", visible: :visible
    assert_match(/view=map/, current_url)
    assert_equal "0 0 1648 814", page.evaluate_script("document.querySelector('.overview__stage-svg').getAttribute('viewBox')")
    assert_selector "image[href='/map2-2x.webp']", visible: :all

    page.execute_script("document.querySelector('a.map-region').dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true }))")
    assert_selector ".map-panel", visible: :visible
    assert_match(%r{/map/1\z}, current_url)
    send_keys :escape
    send_keys :escape
    assert_no_selector ".overview--explored"
  end
end
