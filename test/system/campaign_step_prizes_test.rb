require "application_system_test_case"

class CampaignStepPrizesSystemTest < ApplicationSystemTestCase
  setup do
    page.driver.browser.manage.window.resize_to(1280, 800)
    @patch = ShopItem.create!(name: "Kiverian patch", status: :campaign_only)
    @patch.image.attach(screenshot_upload)
    @patch.save!
    @campaign = create_published_campaign(region_id: 1)
  end

  teardown do
    page.driver.browser.manage.window.resize_to(1400, 1100)
  end

  test "an admin adds a prize node to the trail, and the member claims it on the map" do
    sign_in_as create_user(admin: true, username: "warden")
    visit edit_admin_campaign_path(@campaign)
    within(".trail-segment", match: :first) { find("button[title='Add prize']").click }
    within(".trail-inspector") { select "Kiverian patch", from: "Shop item" }
    assert_selector ".trail-step.is-selected .trail-node__title", text: "Kiverian patch"
    page.execute_script("document.querySelector('.trail-editor').scrollIntoView({ block: 'start' })")
    screenshot "admin_step_prize_inspector"
    click_on "Save campaign"
    assert_text "Campaign saved"
    prize = @campaign.steps.reload.find(&:prize?)
    assert_equal @patch, prize.prize_item
    assert_equal 3, prize.position

    @campaign.steps.find_by!(descriptor: "Ship another").update!(position: 4)
    prize.update!(position: 2)
    user = create_user(username: "bramric", country: "germany", address_line_1: "Marktplatz 1", city: "Bremen",
                       postal_code: "28195", address_first_name: "Bram", address_last_name: "Ric")
    CampaignEnrollment.start!(user: user, campaign: @campaign)
    create_released_project(user: user)
    sign_in_as user
    visit "/map/1"
    within(".campaign-scene__card--ready") { assert_button "Claim Kiverian patch" }
    assert_selector ".campaign-route__stop--prize.campaign-route__stop--done"
    screenshot "campaign_step_prize_claim"
  end

  test "an admin adds a prize while members are on the campaign" do
    CampaignEnrollment.start!(user: create_user(username: "bramric"), campaign: @campaign)
    sign_in_as create_user(admin: true, username: "warden")
    visit edit_admin_campaign_path(@campaign)
    within(".trail-segment", match: :first) { find("button[title='Add prize']").click }
    within(".trail-inspector") { select "Kiverian patch", from: "Shop item" }
    click_on "Save campaign"
    assert_text "Campaign saved"
    screenshot "admin_step_prize_added_with_members"
    assert_equal @patch, @campaign.steps.reload.find(&:prize?).prize_item
  end
end
