# frozen_string_literal: true

require "application_system_test_case"

class CampaignPanelSystemTest < ApplicationSystemTestCase
  setup do
    @campaign = Campaign.create!(region_id: 1, title: "The Kiverian Road", description: "A road with a fork.",
                                 badge_name: "Roadwalker", badge_glyph: "⚑", gem_reward: 2)
    low = @campaign.paths.create!(name: "The low road", description: "One devlog.", position: 1)
    @high = @campaign.paths.create!(name: "The high road", description: "Two devlogs.", position: 2)
    @campaign.steps.create!(position: 1, kind: :ship_project, descriptor: "Ship a project")
    @campaign.steps.create!(position: 2, kind: :write_devlogs, descriptor: "Write a devlog", path: low)
    @campaign.steps.create!(position: 3, kind: :write_devlogs, descriptor: "Write a devlog", path: @high, gems: 1)
    @campaign.steps.create!(position: 4, kind: :write_devlogs, descriptor: "Write another", path: @high)
    @campaign.steps.create!(position: 5, kind: :ship_project, descriptor: "Ship again")
    item = ShopItem.create!(name: "Road patch", status: :hidden)
    item.image.attach(screenshot_upload)
    item.save!
    @campaign.update!(reward_item: item)
    assert @campaign.publish!, @campaign.errors.full_messages.to_sentence

    @user = create_user(username: "bramric")
    enrollment = CampaignEnrollment.start!(user: @user, campaign: @campaign)
    create_released_project(user: @user)
    assert enrollment.reload.choose_path!(@high)
  end

  teardown do
    page.driver.browser.manage.window.resize_to(1400, 1100)
  end

  test "the island header sits inside the panel and switching paths asks first" do
    page.driver.browser.manage.window.resize_to(1280, 800)
    sign_in_as @user
    visit "/map/1"

    card = find(".map-panel__card")
    within(card) do
      within(".map-panel__head") do
        assert_selector ".map-panel__title"
        assert_selector ".back-link", text: "Map"
      end
      assert_selector ".campaign-scene__card", text: "Write a devlog"
      assert_selector ".campaign-route__caption", text: "Step 2 of 4 · The high road"
    end
    card_rect = card.rect
    back_rect = find(".map-panel__head .back-link").rect
    assert_operator back_rect.y, :>=, card_rect.y, "the back button stays inside the panel"
    assert_operator back_rect.x + back_rect.width, :<=, card_rect.x + card_rect.width
    screenshot "campaign_panel_desktop"

    dismiss_confirm(/can't switch paths again/) { click_on "Switch to The low road" }
    assert_equal @high, @user.campaign_enrollments.sole.reload.path

    accept_confirm { click_on "Switch to The low road" }
    assert_selector ".campaign-route__caption", text: "The low road"

    page.driver.browser.manage.window.resize_to(390, 844)
    visit "/map/1"
    assert_selector ".map-panel__head .map-panel__title"
    screenshot "campaign_panel_phone"
  end

  test "a current step with a progress meter shows the count without the step type" do
    @campaign.steps.find_by!(position: 3).update!(requirement: 2, descriptor: "Keep a log")
    sign_in_as @user
    visit "/map/1"

    within(".map-panel__card") do
      card = find(".campaign-scene__card", text: "Keep a log")
      within(card) do
        assert_selector "[role=meter], meter, progress"
        assert_selector ".campaign-scene__hint", exact_text: "0 of 2"
        assert_no_text "Write devlogs"
      end
    end
    screenshot "audit-leftovers/campaign_panel_meter_step"
  end

  test "the profile comment step links to another member's profile, and a comment there finishes it" do
    step = @campaign.steps.find_by!(position: 3)
    step.update!(kind: :comment_on_profile, descriptor: "Say hello", requirement: 2)
    profiles = %w[wren tiso].map { |username| profile_path(create_user(username: username).username) }
    sign_in_as @user
    visit "/map/1"

    first = within(".map-panel__card .campaign-scene__card", text: "Say hello") do
      assert_no_link "Open feed"
      URI(find_link("Open member profile")[:href]).path
    end
    assert_includes profiles, first
    screenshot "campaign_panel_profile_comment_step"

    click_on "Open member profile"
    assert_current_path first
    fill_in "note_body", with: "Nice projects!"
    click_button "Comment"
    assert_selector ".comment-list", text: "Nice projects!"

    visit "/map/1"
    assert_link "Open member profile", href: (profiles - [ first ]).sole

    click_on "Open member profile"
    fill_in "note_body", with: "Good luck!"
    click_button "Comment"
    assert_selector ".comment-list", text: "Good luck!"
    assert @user.campaign_enrollments.sole.step_completions.exists?(campaign_step: step)
  end

  test "the profile comment step links to the feed when no other member has a public profile" do
    @campaign.steps.find_by!(position: 3).update!(kind: :comment_on_profile, descriptor: "Say hello")
    sign_in_as @user
    visit "/map/1"

    within(".map-panel__card .campaign-scene__card", text: "Say hello") do
      assert_link "Open feed", href: "/feed"
    end
  end

  test "a Fairgrounds step shows its game and target and links to the Fairgrounds" do
    Flipper.enable(:fairgrounds)
    @campaign.steps.find_by!(position: 3).update!(kind: :reach_arcade_target, descriptor: "Pop the tide",
                                                  arcade_game: "tide", arcade_target: 40)
    sign_in_as @user
    visit "/map/1"

    within(".map-panel__card .campaign-scene__card", text: "Pop the tide") do
      assert_text "Tide Pop, 40+ bubbles"
      assert_no_text "Reach a target"
      assert_link "Open Fairgrounds", href: "/map/arcade"
    end
    screenshot "campaign_panel_arcade_step"
  ensure
    Flipper.disable(:fairgrounds)
  end

  test "the route numbers the longest path, and the cards show who else is on a step or at the fork" do
    page.driver.browser.manage.window.resize_to(1280, 800)
    2.times { |n| CampaignEnrollment.start!(user: create_user(username: "crowd#{n}"), campaign: @campaign) }
    wren = create_user(username: "wren")
    enrollment = CampaignEnrollment.start!(user: wren, campaign: @campaign)
    sign_in_as wren
    visit "/map/1"

    within(".map-panel__card") do
      card = find(".campaign-scene__card", text: "Ship a project")
      assert_equal 2, card.all(".avatar-stack__link").size
      assert_selector ".campaign-route__stop[aria-label='Step 4, ahead: Ship again']"
      assert_no_button "Pick", exact: true
    end

    chooser = create_user(username: "chooser")
    CampaignEnrollment.start!(user: chooser, campaign: @campaign)
    create_released_project(user: chooser)
    create_released_project(user: wren)
    assert enrollment.reload.at_fork?
    visit "/map/1"
    within(".map-panel__card") do
      assert_selector ".campaign-route__stop[aria-label='Step 1, done: Ship a project']"
      assert_selector ".campaign-route__stop[aria-label='Step 4, ahead: Ship again']"
      assert_selector ".campaign-fork__legend .avatar-stack__link", count: 1
      find(".campaign-fork__reply", text: "The high road").click
      assert_selector ".campaign-scene__line", text: "Two devlogs."
      click_button "Pick", exact: true
    end

    within(".map-panel__card") do
      assert_selector ".campaign-route__stop[aria-label='Step 3, ahead: Write another']"
      assert_selector ".campaign-scene__card", text: "Write a devlog"
      assert_button "Switch to The low road"
    end
    assert_equal @high, enrollment.reload.path
  end
end
