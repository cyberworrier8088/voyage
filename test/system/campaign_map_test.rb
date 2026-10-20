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
    assert_selector "a.map-region", count: 1
    assert_selector "g.map-region--locked", count: WorldMap::STATES.size - 1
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
    assert_no_selector ".map-trail__sprite"
    click_on "Start campaign"
    assert_no_button "Start campaign"
    assert_selector ".map-trail__sprite[data-facing]", visible: :all
    sprite = find(".map-trail__sprite", visible: :all)
    assert_equal "east", sprite["data-facing"]
    assert sprite[:class].include?("map-trail__sprite--mirrored")
    assert_selector ".map-trail__sprite-walk", visible: true
    assert_no_selector ".map-trail__sprite-walk", visible: true, wait: 4
    assert_selector ".map-trail__sprite-still", visible: true
    screenshot "campaign-region-active"

    2.times { create_shipped_project(user: user) }
    enrollment = user.campaign_enrollments.sole
    assert enrollment.reload.completed?
    visit current_path
    assert_selector ".campaign-panel__reward", text: /Your reward is ready!\s+Road patch\s+Ships like a standard shop order/i
    assert_selector ".map-trail__sprite[data-facing='south']", visible: :all
    screenshot "campaign-region-reward-ready"
    fill_in "user_note", with: "Green, please."
    click_on "Claim Road patch"
    assert_no_button "Claim Road patch"
    assert enrollment.reload.reward_order.present?
    screenshot "campaign-region-claimed"
  end
end
