# frozen_string_literal: true

require "application_system_test_case"

class CampaignMapTest < ApplicationSystemTestCase
  test "the map locks empty regions and the region page walks the trail to a claim" do
    campaign = create_published_campaign(region_id: 1)
    walker = create_user(username: "cornifer")
    CampaignEnrollment.start!(user: walker, campaign: campaign)

    user = create_user(username: "bramric", address_line_1: "1 Crossroads Way")
    sign_in_as user

    visit "/home"
    assert_selector "a.map-region", count: WorldMap::STATES.size
    assert_selector "a.map-region--locked", count: WorldMap::STATES.size - 1
    screenshot "campaign-map-locked"

    # Selenium can't click an SVG <a>, so go straight to where it points.
    visit "/map/#{campaign.region_id}"
    assert_text campaign.title
    find("button.map-trail__node", match: :first).click
    assert_selector ".campaign-steps__detail", visible: true, text: /1 voyager is on this step/i
    assert_selector ".campaign-steps__detail img[alt='#{walker.display_name}']"
    assert_button "Start campaign"
    screenshot "campaign-region-step"
    click_link "Back"
    assert_no_selector ".campaign-steps__detail", visible: true
    assert_selector ".map-panel", visible: true
    find("button.map-trail__node", match: :first).click
    assert_selector ".campaign-steps__detail", visible: true
    send_keys :escape
    assert_no_selector ".campaign-steps__detail", visible: true
    assert_selector ".map-panel", visible: true
    assert_selector ".map-walk[data-walk-facing='south']", visible: :all
    click_on "Start campaign"
    assert_no_button "Start campaign"
    assert_selector ".map-walk[data-walk-facing='east']", visible: :all
    sprite = find(".map-walk--active .map-walk__sprite", visible: :all)
    assert_includes sprite["transform"], "scale(-1 1)"
    assert_includes sprite["href"], "nova-west"
    screenshot "campaign-region-active"

    2.times { create_shipped_project(user: user) }
    enrollment = user.campaign_enrollments.sole
    assert enrollment.reload.completed?
    visit current_path
    assert_selector ".campaign-panel__reward", text: /Your reward is ready!\s+Road patch\s+Ships like a standard shop order/i
    assert_selector ".map-walk[data-walk-facing='south']", visible: :all
    screenshot "campaign-region-reward-ready"
    fill_in "user_note", with: "Green, please."
    click_on "Claim Road patch"
    assert_no_button "Claim Road patch"
    assert enrollment.reload.reward_order.present?
    screenshot "campaign-region-claimed"
  end
end
