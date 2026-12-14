# frozen_string_literal: true

require "application_system_test_case"

class IslandTourSystemTest < ApplicationSystemTestCase
  setup do
    @maker = create_veteran(name: "Cornifer", email: "cornifer@example.com",
                            slack_id: "U0MAPMAKER", tour_seen_at: nil, island_tour_seen_at: nil)
    create_project(user: @maker)
    @campaign = create_published_campaign
    sign_in_as(@maker)
  end

  test "the home walk ending on the map points at the first island once it unlocks" do
    visit overview_path
    assert_selector ".tour__card", text: Ui::TourComponent::HOME_STEPS.first[:title]
    assert_no_selector ".tour__card", text: "Your first island"

    page.execute_script(<<~JS)
      window.Stimulus.getControllerForElementAndIdentifier(document.querySelector(".tour"), "tour").finish()
    JS

    assert_selector ".tour__card", text: "Your first island", wait: 6
    assert_no_selector "[data-region-unlock-target='tour']", visible: :all
    screenshot("island-tour-after-home-walk")

    find("a.map-region[href='#{map_region_path(@campaign.region_id)}'] > polygon", match: :first).click

    assert_no_selector ".tour__card"
    assert_not_nil @maker.reload.tour_seen_at
    Timeout.timeout(5) { sleep 0.1 until @maker.reload.island_tour_seen_at }
  end
end
