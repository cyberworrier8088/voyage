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
    assert_selector ".campaign-steps__band .campaign-steps__head", text: "The low road"

    page.driver.browser.manage.window.resize_to(390, 844)
    visit "/map/1"
    assert_selector ".map-panel__head .map-panel__title"
    screenshot "campaign_panel_phone"
  end

  test "the step list joins steps with a bar, splits into path columns at the fork and shows a chosen path as a band" do
    page.driver.browser.manage.window.resize_to(1280, 800)
    @campaign.steps.find_by!(descriptor: "Ship again")
             .update_columns(descriptor: "Ship again, this time with a longer step name that wraps over several lines")
    2.times { |n| CampaignEnrollment.start!(user: create_user(username: "crowd#{n}"), campaign: @campaign) }
    wren = create_user(username: "wren")
    enrollment = CampaignEnrollment.start!(user: wren, campaign: @campaign)
    sign_in_as wren
    visit "/map/1"

    within(".map-panel__card") do
      current = find(".campaign-steps > .campaign-steps__item--current")
      assert_includes current.text, "Ship a project"
      assert_equal 2, current.all(".avatar-stack__face").size
      assert_no_selector ".campaign-steps__item--current > .campaign-steps__row a"
      assert_selector ".campaign-steps__band .campaign-steps__column", count: 2
      assert_no_button "Pick"
    end
    screenshot "campaign_steps_rail"

    chooser = create_user(username: "chooser")
    CampaignEnrollment.start!(user: chooser, campaign: @campaign)
    create_shipped_project(user: chooser)
    create_shipped_project(user: wren)
    assert enrollment.reload.at_fork?
    visit "/map/1"
    within(".map-panel__card") do
      assert_selector ".campaign-steps > .campaign-steps__item--done", text: "Ship a project"
      band = find(".campaign-steps__band.campaign-steps__item--current")
      assert_includes band.find(".campaign-steps__head").text, "Choose a path"
      assert_selector ".campaign-steps__head .avatar-stack__link", count: 1
      high = find(".campaign-steps__column", text: "The high road")
      assert_equal %w[2 3], high.all(".campaign-steps__mark").map(&:text)
      assert_equal "4", find(".campaign-steps > .campaign-steps__item", text: "Ship again").find(".campaign-steps__mark").text
      screenshot "campaign_steps_fork"
      within(high) { click_on "Pick" }
    end

    within(".map-panel__card") do
      assert_selector ".campaign-steps__band .campaign-steps__head", text: "The high road"
      assert_selector ".campaign-steps__head button", text: "Switch to The low road"
      assert_selector ".campaign-steps__nested .campaign-steps__item--current", text: "Write a devlog"
      assert_no_selector ".campaign-steps__column"
    end
    assert_selector ".campaign-steps__band > .campaign-steps__path-description", text: "Two devlogs."
    assert_equal @high, enrollment.reload.path
    assert_bar_reaches_marks
    screenshot "campaign_steps_path_chosen"
    phone_screenshot "campaign_steps_path_chosen_phone"
  end

  test "the step list fits a phone at the fork" do
    wren = create_user(username: "wren")
    CampaignEnrollment.start!(user: wren, campaign: @campaign)
    create_shipped_project(user: wren)
    sign_in_as wren
    phone_screenshot "campaign_steps_fork_phone"
    within(".campaign-steps__band") do
      columns = all(".campaign-steps__column").map(&:rect)
      assert_equal columns.first.y, columns.last.y, "path columns sit side by side"
      all(".campaign-steps__column .key").each { |button| assert_operator button.rect.height, :>=, 24 }
    end
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=,
                    page.evaluate_script("window.innerWidth"), "the page scrolls sideways"
  end

  private

  def phone_screenshot(name)
    page.driver.browser.manage.window.resize_to(390, 844)
    visit "/map/1"
    page.execute_script("document.querySelector('.map-panel:not([hidden]) .campaign-panel').scrollIntoView({ block: 'start' })")
    screenshot name
  end

  # The bar under each top-level row ends 1.125rem below the row; it has to reach the next mark.
  def assert_bar_reaches_marks
    gaps = page.evaluate_script(<<~JS)
      [...document.querySelectorAll(".campaign-steps > .campaign-steps__item:not(.campaign-steps__band)")].flatMap((item) => {
        const next = item.nextElementSibling
        const mark = next?.querySelector(":scope > .campaign-steps__row .campaign-steps__mark")
        if (!mark) return []
        const barEnd = item.getBoundingClientRect().bottom + 1.125 * 16
        return barEnd < mark.getBoundingClientRect().top + 2 ? [next.textContent.trim()] : []
      })
    JS
    assert_empty gaps, "the step bar stops short of these marks"
  end
end
