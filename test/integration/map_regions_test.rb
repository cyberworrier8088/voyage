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

    assert_select ".campaign-steps__item", text: /3 voyagers are on this step/ do |step|
      assert_select step, "a[href=?]", profile_path("hornet")
      assert_select step, "a[href=?]", profile_path("quirrel")
      assert_select step, "span", text: "+1"
    end
    assert_select ".campaign-steps__item", text: /1 voyager is on this step/ do |step|
      assert_select step, "a[href=?]", profile_path("cloth")
    end
    assert_select ".campaign-steps__item", text: /1 voyager has beaten this campaign/ do |step|
      assert_select step, "a[href=?]", profile_path("tiso")
    end

    File.write(Rails.root.join("tmp/screenshots/map_trail_crowds.html"), response.body)
  end
end
