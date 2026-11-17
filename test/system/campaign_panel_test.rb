# frozen_string_literal: true

require "application_system_test_case"

class CampaignPanelSystemTest < ApplicationSystemTestCase
  setup do
    @campaign = Campaign.create!(region_id: 1, title: "The Kiverian Road", description: "A road with a fork.",
                                 badge_name: "Roadwalker", badge_glyph: "⚑", gem_reward: 2)
    low = @campaign.paths.create!(name: "The low road", description: "One devlog.", position: 1)
    @high = @campaign.paths.create!(name: "The high road", description: "Two devlogs.", position: 2)
    @campaign.steps.create!(position: 1, kind: :ship_project, descriptor: "Ship a project", coins: 3)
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
    create_shipped_project(user: @user)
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
        assert_selector ".map-panel__back"
      end
      assert_selector ".campaign-steps__item--current", text: "Write a devlog"
    end
    card_rect = card.rect
    back_rect = find(".map-panel__back").rect
    assert_operator back_rect.y, :>=, card_rect.y, "the back button stays inside the panel"
    assert_operator back_rect.x + back_rect.width, :<=, card_rect.x + card_rect.width
    screenshot "campaign_panel_desktop"

    dismiss_confirm(/can't switch paths again/) { click_on "Switch to The low road" }
    assert_equal @high, @user.campaign_enrollments.sole.reload.path

    accept_confirm { click_on "Switch to The low road" }
    assert_selector ".campaign-steps__item--done", text: "The low road"

    page.driver.browser.manage.window.resize_to(390, 844)
    visit "/map/1"
    assert_selector ".map-panel__head .map-panel__title"
    screenshot "campaign_panel_phone"
  end
end
