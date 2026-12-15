# frozen_string_literal: true

require "test_helper"

class CampaignEnrollmentsTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user(username: "bramric", country: "germany", address_line_1: "Marktplatz 1",
                        city: "Bremen", postal_code: "28195", address_first_name: "Bram",
                        address_last_name: "Ric")
    sign_in_as @user
  end

  test "starting a campaign enrolls the user" do
    campaign = create_published_campaign

    post campaign_enrollments_path, params: { campaign_id: campaign.id }

    assert_redirected_to map_region_path(campaign.region_id)
    assert @user.campaign_enrollments.active.exists?(campaign: campaign)
  end

  test "an unpublished campaign cannot be started" do
    campaign = create_published_campaign
    campaign.unpublish!

    post campaign_enrollments_path, params: { campaign_id: campaign.id }

    assert_response :not_found
    assert_not @user.campaign_enrollments.exists?
  end

  test "claiming the reward places a zero-cost order once" do
    campaign = create_published_campaign
    enrollment = CampaignEnrollment.create!(campaign: campaign, user: @user, status: :completed,
                                            started_at: 1.day.ago, completed_at: Time.current)
    Campaigns::Progress.reward!(enrollment)

    post claim_reward_campaign_enrollment_path(enrollment),
         params: { user_note: "Ship it in green please" }

    order = enrollment.reload.reward_order
    assert order.present?
    assert_equal 0, order.total_coins
    assert_equal 0, order.total_gems
    assert_equal "europe", order.region
    assert_equal "Ship it in green please", order.user_note
    assert_equal "Bram Ric", order.shipping_name
    assert_includes order.shipping_address, "Marktplatz 1"
    assert order.placed?

    post claim_reward_campaign_enrollment_path(enrollment)
    assert_equal 1, ShopOrder.count
  end

  test "cancelling a claimed reward order lets the reward be claimed again" do
    campaign = create_published_campaign
    enrollment = CampaignEnrollment.create!(campaign: campaign, user: @user, status: :completed,
                                            started_at: 1.day.ago, completed_at: Time.current)
    Campaigns::Progress.reward!(enrollment)
    post claim_reward_campaign_enrollment_path(enrollment)
    first = enrollment.reload.reward_order

    post cancel_shop_order_path(first)
    follow_redirect!
    assert first.reload.cancelled?
    assert_nil enrollment.reload.reward_order_id
    assert enrollment.reward_pending?
    assert_no_match(/coins are back/, response.body)
    File.write(Rails.root.join("tmp/screenshots/reward_order_cancelled.html"), response.body)

    post claim_reward_campaign_enrollment_path(enrollment)
    assert enrollment.reload.reward_order.placed?
    assert_not_equal first.id, enrollment.reward_order_id
  end

  test "claiming without an address on file is refused" do
    @user.update!(address_line_1: nil)
    campaign = create_published_campaign
    enrollment = CampaignEnrollment.create!(campaign: campaign, user: @user, status: :completed,
                                            started_at: 1.day.ago, completed_at: Time.current)
    Campaigns::Progress.reward!(enrollment)

    post claim_reward_campaign_enrollment_path(enrollment)

    assert_redirected_to map_region_path(campaign.region_id)
    assert_nil enrollment.reload.reward_order_id
    assert_equal 0, ShopOrder.count
  end

  test "declining the reward records it and blocks a later claim" do
    campaign = create_published_campaign
    enrollment = CampaignEnrollment.create!(campaign: campaign, user: @user, status: :completed,
                                            started_at: 1.day.ago, completed_at: Time.current)
    Campaigns::Progress.reward!(enrollment)

    post decline_reward_campaign_enrollment_path(enrollment)
    assert enrollment.reload.reward_declined_at.present?

    post claim_reward_campaign_enrollment_path(enrollment)
    assert_nil enrollment.reload.reward_order_id
    assert_equal 0, ShopOrder.count
  end

  test "an unfinished enrollment has no reward to claim" do
    campaign = create_published_campaign
    enrollment = CampaignEnrollment.start!(user: @user, campaign: campaign)

    post claim_reward_campaign_enrollment_path(enrollment)
    assert_equal 0, ShopOrder.count
  end

  test "someone else's enrollment 404s" do
    campaign = create_published_campaign
    other = CampaignEnrollment.create!(campaign: campaign, user: create_user, status: :completed,
                                       started_at: 1.day.ago, completed_at: Time.current)

    post claim_reward_campaign_enrollment_path(other)
    assert_response :not_found
  end
end
