# frozen_string_literal: true

require "test_helper"

class NextStepTest < ActionDispatch::IntegrationTest
  SAVED = Rails.root.join("tmp/screenshots/landing-and-home")

  test "Cecil and the journal offer the same action as a member moves through the steps" do
    create_tutorial_reward
    user = connected_user(tour_seen_at: nil)
    create_tutorial_project(user)
    sign_in_as(user)
    assert_same_action "Go to shop", shop_path

    user.decline_tutorial_reward!
    assert_same_action "New project", new_project_path

    draft = create_project(user: user, title: "Lumafly Lantern")
    assert_same_action "Open project", project_path(draft)

    rejected = create_shipped_project(user: user, title: "Wayward Compass")
    rejected.reject!(reviewer: create_reviewer, reason: "The demo link 404s.")
    assert_same_action "Open project", project_path(rejected)
    save "next-step-rejected"
  end

  test "an unlinked member is asked to connect Hackatime by both" do
    user = create_user(name: "Tiso")
    create_project(user: user)
    sign_in_as(user)

    get overview_path

    assert_select ".next-step form[action=?] button", "/auth/hackatime?back=1", text: "Connect Hackatime"
    assert_select ".cecil__bubble form[action=?] button", "/auth/hackatime?back=1", text: "Connect Hackatime"
    save "next-step-hackatime"
  end

  test "Cecil offers no new project while submissions are locked" do
    user = connected_user(tour_seen_at: nil)
    sign_in_as(user)
    Setting.lock!

    get overview_path
    assert_select ".cecil__bubble"
    assert_select ".cecil__bubble a[href=?]", new_project_path, count: 0

    Setting.unlock!
    create_shipped_project(user: user)
    Setting.lock!

    get overview_path
    assert_select ".cecil__bubble a[href=?]", new_project_path, count: 0
    save "next-step-locked"
  end

  test "Cecil stops mentioning a rejection once its notification is read, while the journal keeps it" do
    user = connected_user
    rejected = create_shipped_project(user: user, title: "Wayward Compass")
    rejected.reject!(reviewer: create_reviewer, reason: "The demo link 404s.")
    user.notifications.update_all(read_at: Time.current)
    sign_in_as(user)

    get overview_path

    assert_select ".next-step a.next-step__action[href=?]", project_path(rejected), text: "Open project"
    assert_select ".cecil__line", text: /was rejected/, count: 0
  end

  test "Cecil pitches a campaign the member hasn't finished or parked" do
    user = connected_user
    reviewer = create_user(admin: true)
    project = create_shipped_project(user: user)
    record_ship_hours(project, seconds: 4 * 3600)
    project.approve!(reviewer: reviewer, message: "Good.", justification: nil,
                     hours: project.next_hour_review(reviewer: reviewer))
    user.notifications.update_all(read_at: Time.current)
    finished, parked, fresh = (1..3).map { create_published_campaign(region_id: it, title: "Road #{it}") }
    user.campaign_enrollments.create!(campaign: finished, started_at: 2.days.ago, status: :completed, completed_at: 1.day.ago)
    user.campaign_enrollments.create!(campaign: parked, started_at: 2.days.ago, status: :parked)
    sign_in_as(user)

    get overview_path

    assert_select ".cecil__bubble a[href=?]", map_region_path(fresh.region_id), text: "See #{fresh.region_name}"
  end

  test "Cecil points a member with no project at the first campaign until they join it" do
    user = connected_user
    campaign = create_published_campaign
    sign_in_as(user)

    get overview_path

    assert_select ".cecil__bubble a[href=?]", map_region_path(campaign.region_id), text: "See #{campaign.region_name}"
    assert_select ".next-step a.next-step__action[href=?]", new_project_path
    save "next-step-campaign-first"

    post campaign_enrollments_path, params: { campaign_id: campaign.id }
    get overview_path

    assert_select ".cecil__bubble a[href=?]", new_project_path, text: "New project"
  end

  test "Cecil pitches no campaign to a member who can't start one" do
    user = connected_user(aged_out: true)
    create_published_campaign
    sign_in_as(user)

    get overview_path

    assert_select ".cecil__bubble a[href=?]", inventory_path
  end

  private

  def assert_same_action(label, href)
    get overview_path

    assert_select ".next-step a.next-step__action[href=?]", href, text: /#{label}\z/
    assert_select ".cecil__bubble a[href=?]", href, text: label
  end

  def save(name)
    FileUtils.mkdir_p(SAVED)
    File.write(SAVED.join("#{name}.html"), response.body)
  end
end
