# frozen_string_literal: true

require "application_system_test_case"

class CampaignMapTest < ApplicationSystemTestCase
  test "the map locks empty regions and the region page walks the trail to a claim" do
    campaign = create_published_campaign(region_id: 1)
    walker = create_user(username: "cornifer")
    CampaignEnrollment.start!(user: walker, campaign: campaign)

    user = create_user(username: "bramric")
    sign_in_as user

    visit "/home"
    assert_selector "a.map-region", count: 1
    assert_selector "g.map-region--locked", count: WorldMap::STATES.size - 1
    screenshot "campaign-map-locked"

    # Selenium can't click an SVG <a>, so go straight to where it points.
    visit "/map/#{campaign.region_id}"
    assert_text campaign.title
    # Who is standing on a step lives in a popover behind the trail node.
    find("button.map-trail__node", match: :first).click
    assert_selector ".map-trail__popover", visible: true, text: /step 1 of 2/i
    assert_selector "img[alt='#{walker.display_name}']"
    screenshot "campaign-region-popover"
    send_keys :escape
    assert_no_selector ".map-trail__popover", visible: true
    click_on "Start campaign"
    assert_text "You're on #{campaign.title} now."
    screenshot "campaign-region-active"

    # Two real ships walk the whole trail through the progress engine.
    2.times { create_shipped_project(user: user) }
    enrollment = user.campaign_enrollments.sole
    assert enrollment.reload.completed?
    visit current_path
    assert_text "Claim Road patch and it ships like any shop order"
    fill_in "user_note", with: "Green, please."
    click_on "Claim Road patch"
    assert_text "ships once it's fulfilled"
    assert enrollment.reload.reward_order.present?
    screenshot "campaign-region-claimed"
  end
end
