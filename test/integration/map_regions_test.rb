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
    assert_select ".campaign-summary", text: /Step 1 of 2/
  end

  test "the trail counts everyone on each step and at the finish, drawing only visible profiles" do
    campaign = create_published_campaign(region_id: 1)
    first, second = campaign.steps.to_a
    enroll = lambda do |user, done: [], status: :active|
      enrollment = CampaignEnrollment.create!(user: user, campaign: campaign, started_at: Time.current, status: status)
      done.each { |step| enrollment.step_completions.create!(campaign_step: step) }
    end

    enroll.call(create_user(username: "hornet"))
    enroll.call(create_user(username: "quirrel"), status: :parked)
    enroll.call(create_user(username: "zote").tap { |user| user.update_column(:username, nil) })
    enroll.call(create_user(username: "cloth"), done: [ first ])
    enroll.call(create_user(username: "tiso"), done: [ first, second ], status: :completed)

    get map_region_path(1)

    assert_select ".map-trail__popover", text: /3 voyagers are on this step/ do |popover|
      assert_select popover, "a[href=?]", profile_path("hornet")
      assert_select popover, "a[href=?]", profile_path("quirrel")
      assert_select popover, "span", text: "+1"
    end
    assert_select ".map-trail__popover", text: /1 voyager is on this step/ do |popover|
      assert_select popover, "a[href=?]", profile_path("cloth")
    end
    assert_select ".map-trail__popover", text: /1 voyager has beaten this campaign/ do |popover|
      assert_select popover, "a[href=?]", profile_path("tiso")
    end

    File.write(Rails.root.join("tmp/screenshots/map_trail_crowds.html"), response.body)
  end

  test "an unknown region 404s" do
    get map_region_path(99)
    assert_response :not_found
  end
end
