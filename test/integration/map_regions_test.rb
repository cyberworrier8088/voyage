# frozen_string_literal: true

require "test_helper"

class MapRegionsTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user(username: "bramric")
    sign_in_as @user
  end

  test "a locked region page redirects home" do
    get map_region_path(2)
    assert_redirected_to overview_path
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

  test "an unknown region 404s" do
    get map_region_path(99)
    assert_response :not_found
  end
end
