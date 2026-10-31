# frozen_string_literal: true

require "application_system_test_case"

class AdminCampaignEditorTest < ApplicationSystemTestCase
  setup do
    @campaign = Campaign.create!(region_id: 1, title: "The Kiverian Road", description: "A road.",
                                 steps_attributes: [
                                   { position: 1, kind: "ship_project", requirement: 1, descriptor: "Ship a game" },
                                   { position: 2, kind: "write_devlogs", requirement: 2, descriptor: "Write it up" }
                                 ])
    sign_in_as create_user(admin: true)
  end

  test "a new path and a step moved onto it save in one submit" do
    visit edit_admin_campaign_path(@campaign)
    assert_no_selector ".trail-branch"
    assert_selector ".trail-inspector__problems", text: "at least two ship-a-project steps"

    click_on "Add fork"
    assert_selector ".trail-branch", count: 2
    assert_no_button "Add fork"
    fill_in "Path name", with: "The low road"
    find(".trail-node", text: "Unnamed path").click
    fill_in "Path name", with: "The high road"
    assert_selector ".trail-inspector__problems", text: "The low road has no steps."

    find(".trail-node", text: "Write it up").click
    assert_field "Title", with: "Write it up"
    click_on "↓ Down"
    within(".trail-branch", text: "The low road") { assert_selector ".trail-step", text: "Write it up" }
    assert_no_selector ".trail-inspector__problems", text: "The low road has no steps"
    page.execute_script("window.scrollTo(0, 0)")
    screenshot "admin_campaign_form_top"
    page.execute_script("document.querySelector('.trail-editor').scrollIntoView({ block: 'start' })")
    screenshot "admin_campaign_trail_editor"

    find(".trail-node", text: "The high road").click
    click_on "Delete path"
    assert_no_selector ".trail-node", text: "The high road"
    assert_selector ".trail-inspector__problems", text: "A fork needs at least two paths."

    click_on "Save campaign"
    assert_text "Campaign saved."
    path = @campaign.reload.paths.sole
    assert_equal "The low road", path.name
    assert_equal [ "Write it up" ], @campaign.steps_on(path).map(&:descriptor)
    assert_equal [ "Ship a game" ], @campaign.steps_before_fork.map(&:descriptor)
  end

  test "the minimum circuit size shows only for a circuit streak step and saves with it" do
    visit edit_admin_campaign_path(@campaign)
    find(".trail-node", text: "Write it up").click
    assert_no_field "Minimum circuit size"

    select "Keep a circuit streak going", from: "Action"
    fill_in "Minimum circuit size", with: "3"
    assert_selector ".trail-node__kind", text: "Keep a circuit streak going ×2"
    screenshot "admin_campaign_circuit_streak_step"

    click_on "Save campaign"
    assert_text "Campaign saved."
    step = @campaign.steps.find_by!(descriptor: "Write it up")
    assert step.circuit_streak?
    assert_equal 3, step.min_members
  end
end
