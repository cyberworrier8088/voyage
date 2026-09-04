# frozen_string_literal: true

require "test_helper"

class MapRegionsTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user(username: "bramric")
    sign_in_as @user
  end

  test "the home map links only regions with a published campaign" do
    campaign = create_published_campaign(region_id: 1)

    get overview_path

    assert_response :success
    assert_select "a.map-region", count: 1
    assert_select "g.map-region--locked", count: WorldMap::STATES.size - 1
  end

  test "a locked region page redirects home" do
    get map_region_path(2)
    assert_redirected_to overview_path
  end

  test "an unlocked region page shows the campaign trail" do
    campaign = create_published_campaign(region_id: 1)
    walker = create_user(username: "cornifer")
    CampaignEnrollment.start!(user: walker, campaign: campaign)

    get map_region_path(1)

    assert_response :success
    assert_select "a[href=?]", overview_path, text: /Back to the map/
    assert_select "h3", text: campaign.title
    assert_select "button.map-trail__node", count: campaign.steps.count + 1
    assert_select "svg[data-map-zoom-narrow-value]"
    assert_select ".map-trail__popover", text: /Ship a project/
    # The enrolled walker's portrait sits in the first step's popover.
    assert_select "a[href=?]", profile_path(walker.username)
    # The same steps as a list, for anyone who can't work the trail nodes.
    assert_select "ol.campaign-steps li", count: campaign.steps.count
    assert_select "ol.campaign-steps li.campaign-steps__item--ahead", count: campaign.steps.count
  end

  test "an enrolled viewer sees their current step marked in the list" do
    campaign = create_published_campaign(region_id: 1)
    CampaignEnrollment.start!(user: @user, campaign: campaign)

    get map_region_path(1)

    assert_select "ol.campaign-steps li.campaign-steps__item--current[aria-current=step]",
                  count: 1, text: /Ship a project/
    assert_select "form[action=?]", campaign_enrollments_path, count: 0
  end

  test "the home page names the viewer's campaign and where they are in it" do
    campaign = create_published_campaign(region_id: 1)

    get overview_path
    assert_select ".campaign-summary a[href=?]", map_region_path(1), text: campaign.title

    CampaignEnrollment.start!(user: @user, campaign: campaign)
    get overview_path
    assert_select ".campaign-summary", text: /step 1 of 2/
  end

  test "a completed enrollment offers the claim form" do
    campaign = create_published_campaign(region_id: 1)
    CampaignEnrollment.create!(campaign: campaign, user: @user, status: :completed,
                               started_at: 1.day.ago, completed_at: Time.current)

    get map_region_path(1)

    assert_response :success
    assert_select "form[action=?]", claim_reward_campaign_enrollment_path(@user.campaign_enrollments.sole)
    assert_select "textarea#user_note"
  end

  test "an unknown region 404s" do
    get map_region_path(99)
    assert_response :not_found
  end
end
