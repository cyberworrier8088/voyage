# frozen_string_literal: true

require "test_helper"

class MapRegionsTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user(username: "bramric")
    sign_in_as @user
  end

  test "NPC portraits load in a fixed number of queries however many paths have one" do
    campaign = create_published_campaign(region_id: 1, npc_name: "Fenn", lore: "Shearing season's close!")
    campaign.npc_portrait.attach(screenshot_upload)
    add_path = lambda do |n|
      path = campaign.paths.create!(name: "Path #{n}", position: n, npc_name: "Npc #{n}", description: "Line #{n}!")
      path.npc_portrait.attach(screenshot_upload)
      campaign.steps.create!(position: n + 2, kind: :ship_project, descriptor: "Ship #{n}", path: path)
    end
    add_path.(1)
    add_path.(2)
    CampaignEnrollment.start!(user: @user, campaign: campaign)
    2.times { create_released_project(user: @user) }
    assert @user.campaign_enrollments.sole.at_fork?
    get map_region_path(1)
    two = attachment_queries { get map_region_path(1) }

    add_path.(3)
    add_path.(4)
    get map_region_path(1)
    assert_response :success
    assert_select ".campaign-scene__speaker", text: "Npc 4"
    assert_select ".campaign-scene__portrait", 5
    assert_equal two, attachment_queries { get map_region_path(1) }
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

    assert_select ".campaign-scene__card", text: /3 voyagers are on this step/ do |step|
      assert_select step, "a[href=?]", profile_path("hornet")
      assert_select step, "a[href=?]", profile_path("quirrel")
      assert_select step, "span", text: "+1"
    end
    assert_select ".campaign-scene__card", text: /1 voyager is on this step/ do |step|
      assert_select step, "a[href=?]", profile_path("cloth")
    end
    assert_select ".campaign-scene__card", text: /1 voyager has beaten this campaign/ do |step|
      assert_select step, "a[href=?]", profile_path("tiso")
    end

    File.write(Rails.root.join("tmp/screenshots/map_trail_crowds.html"), response.body)
  end

  private

  def attachment_queries(&block)
    count = 0
    counter = ->(*, payload) { count += 1 if payload[:sql].include?("active_storage") }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &block)
    count
  end
end
