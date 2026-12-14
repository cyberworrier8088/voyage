# frozen_string_literal: true

require "test_helper"

# Ship steps count once a reviewer approves the ship; the campaign's final reward waits for the fraud check.
class CampaignShipCertificationTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user
    @campaign = create_published_campaign
    @enrollment = CampaignEnrollment.start!(user: @user, campaign: @campaign)
    @reviewer = create_reviewer
  end

  def approve_held(project)
    project.update_columns(integrity_status: Project.integrity_statuses[:pending])
    project.reload.ship!(actor: @user) unless project.submitted?
    record_ship_hours(project.reload, seconds: 6 * 3600)
    project.approve!(reviewer: @reviewer, message: "Nice.", justification: "Checked.",
                     hours: project.next_hour_review(reviewer: @reviewer))
    project.reload
  end

  def pass_check(project)
    project.reload.store_integrity!(passed: true)
    project.apply_integrity!(passed: true)
    project.reload
  end

  def campaign_reward = LedgerEntry.campaign_completed.where(user: @user, source: @campaign)

  test "an approved ship counts toward the step while its fraud check is still pending" do
    project = approve_held(create_shipped_project(user: @user))

    assert project.awaiting_release?
    assert @enrollment.reload.done?(@campaign.steps.order(:position).first)
  end

  test "the final reward waits for every counted ship to pass the fraud check, then pays once" do
    first = approve_held(create_shipped_project(user: @user))
    second = approve_held(create_shipped_project(user: @user))

    assert @enrollment.reload.completed?
    assert_empty campaign_reward
    assert_not @user.badges.exists?(key: @campaign.badge_key)
    assert_not @enrollment.reward_pending?

    sign_in_as @user
    get map_region_path(@campaign.region_id)
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/campaign_reward_held.html"), response.body)
    assert_includes response.body, "Awaiting fraud check"

    pass_check(first)
    assert_empty campaign_reward

    pass_check(second)
    pass_check(second)
    assert_equal [ @campaign.gem_reward ], campaign_reward.pluck(:gems)
    assert @user.badges.exists?(key: @campaign.badge_key)
    assert @enrollment.reload.reward_pending?
  end

  test "a failed fraud check keeps the final reward held" do
    approve_held(create_shipped_project(user: @user))
    failed = approve_held(create_shipped_project(user: @user))

    failed.store_integrity!(passed: false, reason: "Hours look padded.")
    failed.apply_integrity!(passed: false)

    assert @enrollment.reload.completed?
    assert_empty campaign_reward
    assert_not @enrollment.reward_pending?
  end

  test "a ship approved before ship steps counted at approval still counts once, when its check passes" do
    project = approve_held(create_shipped_project(user: @user))
    @enrollment.step_actions.delete_all
    @enrollment.step_completions.delete_all

    pass_check(project)

    assert_equal 1, @enrollment.reload.step_actions.count
    assert @enrollment.done?(@campaign.steps.order(:position).first)
  end

  test "a ship counted on one campaign isn't counted again on another when its check passes" do
    project = approve_held(create_shipped_project(user: @user))
    other = create_published_campaign(region_id: 2, title: "Blair")
    @enrollment.update!(status: :parked)
    switched = CampaignEnrollment.create!(user: @user, campaign: other, status: :active, started_at: Time.current)

    pass_check(project)

    assert_empty switched.reload.step_actions
  end

  test "a held ship shows as awaiting fraud check on the project, quest board, coin popover and coins page" do
    project = create_shipped_project(user: @user)
    create_devlog(project, media: [ screenshot_upload ])
    project.devlogs.each { it.approve!(reviewer: @reviewer) }
    project = approve_held(project)
    expected = project.coins_awaiting_check
    assert_operator expected, :>, 0

    sign_in_as @user
    get project_path(project)
    assert_includes response.body, "awaiting fraud check"
    assert Quests::Standing.new(Quests::CATALOGUE.find { it.key == "devlog_one" }, @user).awaiting_check?
    get overview_path
    assert_select ".balance-popover__row dt", text: "Awaiting fraud check"
    get coins_path
    assert_includes response.body, "#{expected} awaiting fraud check"
    File.write(Rails.root.join("tmp/screenshots/coins_awaiting_fraud_check.html"), response.body)

    pass_check(project)
    assert_equal 0, @user.reload.coins_awaiting_check
  end

  test "a campaign with no ship steps pays its reward as soon as it's finished" do
    @campaign.steps.each { it.update!(kind: :write_devlogs, descriptor: "Write a devlog") }
    project = create_project(user: @user)

    create_devlog(project, media: [ screenshot_upload ])
    create_devlog(project, media: [ screenshot_upload ])

    assert @enrollment.reload.completed?
    assert_equal [ @campaign.gem_reward ], campaign_reward.pluck(:gems)
  end
end
