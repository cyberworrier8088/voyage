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
    get overview_path
    assert_includes response.body, "Your reward is awaiting a fraud check."
    slack = Slack::Blocks.fallback(Slack::Blocks.render("notices/campaign_complete", user: @user, campaign: @campaign,
                                                                                     extra: [], held: true))
    assert_includes slack, "once the fraud check passes"
    assert_not_includes slack, "claim your prize"

    pass_check(first)
    assert_empty campaign_reward

    pass_check(second)
    pass_check(second)
    assert_equal [ @campaign.gem_reward ], campaign_reward.pluck(:gems)
    assert @user.badges.exists?(key: @campaign.badge_key)
    assert @enrollment.reload.reward_pending?
  end

  test "a ship whose check already passed finishes the campaign with its reward and one notice" do
    approve_held(create_shipped_project(user: @user)).then { pass_check(it) }
    project = create_shipped_project(user: @user)
    project.update_columns(integrity_status: Project.integrity_statuses[:passed])
    record_ship_hours(project.reload, seconds: 6 * 3600)
    project.approve!(reviewer: @reviewer, message: "Nice.", justification: "Checked.",
                     hours: project.next_hour_review(reviewer: @reviewer))

    assert project.reload.reward_released?
    assert_equal [ @campaign.gem_reward ], campaign_reward.pluck(:gems)
    titles = Notification.where(user: @user, subject: @campaign).pluck(:title)
    assert_equal 1, titles.count("You finished #{@campaign.title}!")
    assert_empty titles.grep(/fraud check/)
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

  test "a ship approved before the member reached the ship step never counts, so they need a new ship" do
    @campaign.steps.order(:position).first.update!(kind: :write_devlogs, descriptor: "Write a devlog")
    early = approve_held(create_shipped_project(user: @user))
    ship_step = @campaign.steps.order(:position).last

    create_devlog(create_project(user: @user), media: [ screenshot_upload ])
    assert_equal ship_step, @enrollment.reload.current_step
    pass_check(early)

    assert_equal 0, @enrollment.reload.progress_on(ship_step)

    approve_held(create_shipped_project(user: @user))
    assert @enrollment.reload.done?(ship_step)
  end

  test "a paid campaign reward goes back on hold for an admin when a counted ship fails its check later" do
    first = pass_check(approve_held(create_shipped_project(user: @user)))
    pass_check(approve_held(create_shipped_project(user: @user)))
    assert_equal [ @campaign.gem_reward ], campaign_reward.pluck(:gems)
    @user.update!(country: "germany", address_line_1: "Marktplatz 1", city: "Bremen", postal_code: "28195",
                  address_first_name: "Bram", address_last_name: "Ric")
    sign_in_as @user
    post claim_reward_campaign_enrollment_path(@enrollment)
    order = @enrollment.reload.reward_order
    assert order&.placed?

    first.store_integrity!(passed: false, reason: "Hours look padded.")
    first.apply_integrity!(passed: false)

    @enrollment.reload
    assert @enrollment.reward_review_at.present?
    assert_not @enrollment.reward_paid?
    assert_equal 0, LedgerEntry.where(user: @user, source: @campaign).sum(:gems)
    assert_not @user.badges.exists?(key: @campaign.badge_key)
    assert order.reload.on_hold?
    assert Notification.exists?(user: @user, subject: @campaign, title: "Your #{@campaign.title} reward is on hold while an admin reviews it.")

    get map_region_path(@campaign.region_id)
    assert_includes response.body, "Reward on hold"
    File.write(Rails.root.join("tmp/screenshots/campaign_reward_admin_review.html"), response.body)

    Campaigns::Progress.release_held_rewards!(@user)
    assert_not @enrollment.reload.reward_paid?

    admin = create_user(admin: true)
    sign_in_as admin
    get admin_campaign_path(@campaign)
    assert_includes response.body, @user.display_name
    post release_reward_admin_campaign_path(@campaign, enrollment_id: @enrollment.id)

    assert @enrollment.reload.reward_paid?
    assert_nil @enrollment.reward_review_at
    assert @user.badges.exists?(key: @campaign.badge_key)
    assert_equal @campaign.gem_reward, LedgerEntry.where(user: @user, source: @campaign).sum(:gems)
  end

  test "reverting a counted ship's approval after the reward was paid puts the reward on hold too" do
    first = pass_check(approve_held(create_shipped_project(user: @user)))
    pass_check(approve_held(create_shipped_project(user: @user)))
    assert @enrollment.reload.reward_paid?

    assert first.revert!(actor: create_user(admin: true), reason: "Hours were padded.")

    assert @enrollment.reload.reward_review_at.present?
    assert_not @enrollment.reward_paid?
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
