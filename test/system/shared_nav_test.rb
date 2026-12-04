# frozen_string_literal: true

require "application_system_test_case"

class SharedNavTest < ApplicationSystemTestCase
  # Firefox won't shrink a window below 500px, so both sizes are emulated in Chrome.
  driven_by :selenium, using: :headless_chrome, options: { name: :shared_nav_chrome }

  setup do
    @maker = connected_user(username: "cornifer", name: "Cornifer")
  end

  teardown do
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: false)
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  # The page-transition curtain is switched off so taps and screenshots never land mid-transition.
  def sign_in_as(user)
    super
    page.execute_script("localStorage.setItem('keep:transitions', 'off')")
    user
  end

  test "a tap opens every info hint on a phone" do
    gemmed = ShopItem.create!(name: "Crystal Lamp", tier: :micro, kind: :fun, stock: 5, gem_cost: 3,
                              description: "A desk lamp with a hand-cut crystal shade that throws patterns on the wall. " * 12)
    gemmed.shop_item_regions.create!(region: :usa, hours: 1)
    campaign = publish_campaign
    CampaignEnrollment.start!(user: @maker, campaign: campaign)
    sign_in_as @maker
    phone

    tap_hint "settings", settings_path(tab: "preferences"), "About dialogue typing"
    tap_hint "gems", shop_item_path(gemmed, region: "usa"), "About gems"
    tap_hint "circuit-none", overview_path(book: "circuit"), "How circuits work"
    tap_hint "campaign", "/map/1", "About this campaign"
    tap_hint "fishing", "/map/fishing", "How to fish"
    tap_hint "tbh", "/map/tbh", "How the tbh islet works"

    Circuit.form!(@maker, name: "The Night Shift")
    tap_hint "circuit", overview_path(book: "circuit"), "How circuits work"

    find(".hint.is-open .hint__button").click
    assert_no_selector ".hint.is-open"
  end

  test "settings, shop item, project, inventory and a map panel share one back pill and one tab style" do
    item = ShopItem.create!(name: "Pico W", tier: :micro, kind: :hardware)
    item.shop_item_regions.create!(region: :usa, hours: 2)
    project = create_project(user: @maker, title: "Map Inks")
    sign_in_as @maker

    visit settings_path
    assert_back_pill "Home", overview_path
    assert_selector ".tab[role=tab][aria-selected=true]", text: "Profile"
    find(".tab[role=tab]", text: "Profile").send_keys(:arrow_right)
    assert_selector ".tab[role=tab][aria-selected=true]", text: "Notifications and playback"
    assert_equal "settings-tab-preferences", page.evaluate_script("document.activeElement.id")
    both_widths "settings"

    visit shop_item_path(item, region: "usa")
    assert_back_pill "Shop", shop_path(region: "usa")
    both_widths "shop-item"

    visit project_path(project)
    assert_back_pill "Projects", projects_path
    both_widths "project"

    visit inventory_path
    assert_selector ".tab[role=tab][aria-selected=true]", text: "Badges"
    both_widths "inventory"

    visit "/map/fishing"
    within(".map-panel[data-region=fishing]") { assert_back_pill "Map", overview_path }
    both_widths "map-panel"
  end

  test "a long project title is cut short in the back pill, not the page" do
    project = create_project(user: @maker, title: "Ein sehr langer Projekttitel 東京の地図インクと海図のための長いプロジェクト名")
    sign_in_as @maker
    phone

    visit edit_project_path(project)
    pill = find("a.back-link", text: "Ein sehr langer")
    assert_equal project_path(project), URI(pill[:href]).path
    width = page.evaluate_script("document.documentElement.clientWidth")
    assert_operator pill.rect.x + pill.rect.width, :<=, width, "the pill runs off the screen"
    assert page.evaluate_script("document.documentElement.scrollWidth <= document.documentElement.clientWidth"),
           "the page scrolls sideways"
    screenshot "shared-nav/long-title-390"
  end

  private

  def tap_hint(name, path, label)
    visit path
    button = find("button.hint__button[aria-label='#{label}']", visible: :visible)
    button.click
    hint = button.find(:xpath, "ancestor::*[contains(concat(' ', @class, ' '), ' hint ')][1]")
    assert hint[:class].split.include?("is-open"), "#{name}: the tap left the hint closed"
    bubble = find("##{button[:'aria-describedby']}", visible: :visible)
    top, bottom, left, right, dock = page.evaluate_script(<<~JS, bubble)
      ((el) => {
        const r = el.getBoundingClientRect()
        return [r.top, r.bottom, r.left, r.right, document.querySelector(".dock").getBoundingClientRect().top]
      })(arguments[0])
    JS
    assert_operator top, :>=, 0, "#{name}: the bubble starts above the screen"
    assert_operator bottom, :<=, dock, "#{name}: the bubble runs under the dock"
    assert_operator left, :>=, 0, "#{name}: the bubble runs off the left edge"
    assert_operator right, :<=, MobileViewport::WIDTH, "#{name}: the bubble runs off the right edge"
    screenshot "shared-nav/hint-#{name}-390"
  end

  def assert_back_pill(label, href)
    pill = find("a.back-link", text: label, match: :first)
    assert_equal href, URI(pill[:href]).request_uri.delete_suffix("?")
  end

  def both_widths(name)
    viewport(1440, 900)
    screenshot "shared-nav/#{name}-1440"
    viewport(MobileViewport::WIDTH, MobileViewport::HEIGHT)
    screenshot "shared-nav/#{name}-390"
    assert page.evaluate_script("document.documentElement.scrollWidth <= document.documentElement.clientWidth"),
           "#{name} scrolls sideways at 390"
    viewport(1440, 900)
  end

  def phone
    viewport(MobileViewport::WIDTH, MobileViewport::HEIGHT)
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: true, maxTouchPoints: 1)
  end

  def viewport(width, height)
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride",
                                    width:, height:, deviceScaleFactor: 1, mobile: width < 1100)
  end

  def publish_campaign
    campaign = Campaign.create!(region_id: 1, title: "The Kiverian Road", description: "A road with a fork.",
                                badge_name: "Roadwalker", badge_glyph: "⚑", gem_reward: 2)
    campaign.steps.create!(position: 1, kind: :ship_project, descriptor: "Ship a project", coins: 3)
    campaign.steps.create!(position: 2, kind: :ship_project, descriptor: "Ship again")
    item = ShopItem.create!(name: "Road patch", status: :hidden)
    item.image.attach(screenshot_upload)
    item.save!
    campaign.update!(reward_item: item)
    assert campaign.publish!, campaign.errors.full_messages.to_sentence
    campaign
  end
end
