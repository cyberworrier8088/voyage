# frozen_string_literal: true

require "test_helper"

class CampaignPathsTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user(username: "bramric")
    sign_in_as @user
    @campaign = forked_campaign
    @short, @long = @campaign.paths.to_a
  end

  # Shared ship step, then a fork (one path with a single devlog step, one with two), then a shared ship step.
  def forked_campaign
    campaign = Campaign.create!(region_id: 1, title: "The Kiverian Road", description: "A road with a fork.",
                                badge_name: "Roadwalker", badge_glyph: "⚑", gem_reward: 2)
    short = campaign.paths.create!(name: "The low road", description: "One devlog.", position: 1)
    long = campaign.paths.create!(name: "The high road", description: "Two devlogs.", position: 2)
    campaign.steps.create!(position: 1, kind: :ship_project, descriptor: "Ship a project", coins: 3,
                           prize: "profile_frame:brass")
    campaign.steps.create!(position: 2, kind: :write_devlogs, descriptor: "Write a devlog", path: short,
                           prize: "avatar_part:headwear/9")
    campaign.steps.create!(position: 3, kind: :write_devlogs, descriptor: "Write a devlog", path: long, gems: 1)
    campaign.steps.create!(position: 4, kind: :write_devlogs, descriptor: "Write another", path: long,
                           prize: "avatar_part:neckwear/4")
    campaign.steps.create!(position: 5, kind: :ship_project, descriptor: "Ship again")
    item = ShopItem.create!(name: "Road patch", status: :hidden)
    item.image.attach(screenshot_upload)
    item.save!
    campaign.update!(reward_item: item)
    assert campaign.publish!, campaign.errors.full_messages.to_sentence
    campaign
  end

  test "a member walks the shared step, picks a path at the fork and earns each step's prize once" do
    enrollment = CampaignEnrollment.start!(user: @user, campaign: @campaign)
    assert_equal 3, enrollment.route.size, "before choosing, the route runs through the first path"

    create_released_project(user: @user)
    enrollment.reload
    assert enrollment.at_fork?
    assert_nil enrollment.current_step
    assert_equal 3, LedgerEntry.where(user: @user, kind: :campaign_step_completed).sum(:coins)
    assert @user.unlocked?(:profile_frame, "brass")

    create_devlog(create_project(user: @user))
    assert_equal 1, enrollment.step_completions.count, "a devlog at the fork counted toward a path"

    get map_region_path(@campaign.region_id)
    assert_response :success
    choices = "form[action='#{choose_path_campaign_enrollment_path(enrollment)}'] input.campaign-fork__radio"
    assert_select choices, count: 2
    assert_select "label.campaign-fork__reply", text: /The high road.*Write a devlog/m
    assert_select ".campaign-scene__line", text: "Two devlogs."
    assert_select ".map-panel__status", text: "Choose a path"
    assert_select ".campaign-fork__legend", text: /Pick a path/
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/campaign_panel_fork.html"), response.body)

    post choose_path_campaign_enrollment_path(enrollment), params: { path_id: @long.id }
    assert_redirected_to map_region_path(@campaign.region_id)
    assert_equal @long, enrollment.reload.path
    assert_equal 4, enrollment.route.size
    assert_equal "Write a devlog", enrollment.current_step.descriptor
    follow_redirect!
    assert_select choices, count: 0
    assert_select ".campaign-route__caption", text: /The high road/
    assert_select ".campaign-scene__card button", text: "Switch to The low road"
    File.write(Rails.root.join("tmp/screenshots/campaign_panel_targeted.html"), response.body)

    post choose_path_campaign_enrollment_path(enrollment), params: { path_id: @short.id }
    assert_equal @short, enrollment.reload.path, "switching before any progress on the path is allowed"
    post choose_path_campaign_enrollment_path(enrollment), params: { path_id: @long.id }

    create_devlog(create_project(user: @user), media: [ screenshot_upload ])
    enrollment.reload
    assert enrollment.path_locked?
    assert_equal 1, @user.reload.gems
    assert_equal "Write another", enrollment.current_step.descriptor
    get map_region_path(@campaign.region_id)
    assert_select ".campaign-scene button", text: /Switch to/, count: 0

    post choose_path_campaign_enrollment_path(enrollment), params: { path_id: @short.id }
    assert_equal @long, enrollment.reload.path, "a path with a finished step can't be left"
    follow_redirect!
    assert_select ".toast-stack", text: /can't switch paths/

    create_devlog(create_project(user: @user), media: [ screenshot_upload ])
    assert @user.unlocked?(:avatar_part, "neckwear/4")
    assert_not @user.unlocked?(:avatar_part, "headwear/9"), "the other path's prize leaked"

    create_released_project(user: @user)
    enrollment.reload
    assert enrollment.completed?
    assert @user.badges.exists?(key: @campaign.badge_key)
    assert_equal 3, @user.reload.gems

    assert_equal 1, LedgerEntry.where(user: @user, kind: :campaign_step_completed, coins: 3).count
    assert_equal 2, LedgerEntry.where(user: @user, kind: :campaign_step_completed).count

    get map_region_path(@campaign.region_id)
    assert_response :success
    assert_select ".campaign-route__stop[aria-label*=?]", "Write another"
    assert_select ".campaign-scene", text: /The low road/, count: 0
    assert_select ".map-panel__status", text: "Completed"
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/campaign_panel.html"), response.body)
  end

  test "a path from another campaign is refused" do
    other = create_published_campaign(region_id: 2, title: "Elsewhere")
    stray = other.paths.create!(name: "Stray", position: 1)
    enrollment = CampaignEnrollment.start!(user: @user, campaign: @campaign)

    post choose_path_campaign_enrollment_path(enrollment), params: { path_id: stray.id }
    assert_response :not_found
    assert_nil enrollment.reload.path
  end

  test "the current ship step says it counts only once the project is approved" do
    CampaignEnrollment.start!(user: @user, campaign: @campaign)

    get map_region_path(@campaign.region_id)
    assert_response :success
    assert_select ".campaign-scene__hint", text: CampaignStep::COUNTING_RULES.fetch("ship_project")
    assert_select ".campaign-scene__hint", text: /h\+ each/, count: 0
    File.write(Rails.root.join("tmp/screenshots/campaign-step-counting-rule.html"), response.body)
  end
end
