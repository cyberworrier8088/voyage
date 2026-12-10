# frozen_string_literal: true

require "application_system_test_case"

class DarkMemberScreensTest < ApplicationSystemTestCase
  test "the island view with an enrolled campaign step panel" do
    Flipper.enable(:island_view)
    campaign = create_published_campaign(region_id: 1)
    member = create_user(username: "bramric")
    CampaignEnrollment.start!(user: member, campaign: campaign)
    page.driver.browser.manage.window.resize_to(1280, 800)
    sign_in_dark member

    visit "/map/#{campaign.region_id}"
    assert_selector ".island-view.island-view--on", wait: 30
    assert_selector ".map-panel__card .campaign-scene__card"
    sleep 3
    shoot "island-step-panel"

    within(".map-panel[data-region='1']") { find(".campaign-route__stop", text: "2").click }
    assert_selector ".map-panel[data-region='1'] .campaign-route__stop[aria-pressed='true']", text: "2"
    shoot "island-step-selected"

    Flipper.disable(:island_view)
    visit "/map/#{campaign.region_id}"
    assert_selector ".map-panel[data-region='1']", visible: :visible
    shoot "flat-map-step-panel"
  end

  test "a campaign not yet started and a locked region" do
    create_published_campaign(region_id: 1)
    sign_in_dark create_user(username: "zote")

    visit "/map/1"
    assert_selector ".map-panel[data-region='1']", visible: :visible
    shoot "campaign-not-started"

    visit "/map/3"
    assert_selector ".map-panel[data-region='3']", visible: :visible
    shoot "region-locked"
  end

  test "onboarding and character creation" do
    visit root_path
    set_dark_cookie
    within(first(".landing-ticket")) do
      fill_in "Your email", with: "stranger@example.com"
      click_button "Start your voyage"
    end
    assert_current_path onboarding_path(step: "character")
    assert_selector ".scene--js:not(.scene--waiting) .scene__lines", wait: 15
    shoot "onboarding-dialogue"

    20.times do
      break if has_selector?(".scene__ask:not([hidden])", wait: 1)

      find(".scene__lines").click
    end
    assert_selector ".scene__ask:not([hidden])"
    shoot "onboarding-username"

    find(".avatar-edit__button").click
    assert_selector "#avatar-dialog[open]"
    click_button "Headwear"
    shoot "onboarding-avatar-dialog"
  end

  test "the home tour for a new member" do
    member = create_veteran(username: "cornifer", tour_seen_at: nil)
    create_project(user: member)
    create_published_campaign
    sign_in_dark member

    visit overview_path
    assert_selector ".tour__card", text: Ui::TourComponent::HOME_STEPS.first[:title]
    shoot "tour-home"
  end

  test "guides index and a guide page" do
    doc = Doc.create!(title: "House rules", heading: "Start",
                      body: "Be kind.\n\n## Shipping\n\nShip a project with a **devlog**, a [link](https://example.com) and `code`.\n\n- one\n- two",
                      published: true)
    Doc.create!(title: "Review rubric", heading: "Reviewing", body: "Check it runs.", published: true)
    sign_in_dark create_user(username: "elderbug")

    visit docs_path
    assert_text "House rules"
    shoot "guides-index"

    visit doc_path(doc)
    assert_text "Be kind."
    shoot "guide-page"
  end

  test "the shop with items, an item page, the checkout dialog and the order flash" do
    lantern = shop_item("Pocket Lantern", hours: 1)
    shop_item("Brass Compass", hours: 4)
    shop_item("Sea Chart", hours: 40)
    buyer = create_veteran(username: "iselda", address_first_name: "Corrin", address_last_name: "Mapwright",
                           address_line_1: "1 Crossroads Way", city: "Dirtmouth", state: "VT",
                           postal_code: "05401", country: "US")
    sign_in_dark buyer

    visit shop_path(region: "usa")
    assert_text "Pocket Lantern"
    shoot "shop-items"

    visit shop_item_path(lantern, region: "usa")
    assert_text "Pocket Lantern"
    shoot "shop-item"

    click_on "Purchase"
    assert_text "Corrin Mapwright"
    shoot "checkout-address"

    click_on "Ship here"
    fill_in "user_note", with: "Leave it at the front desk"
    click_on "Next"
    shoot "checkout-confirm"

    check "terms"
    fill_in "region_confirm", with: ShopItemRegion::LABELS.fetch("usa")
    click_on "Place order"
    assert_text "placed"
    shoot "flash-order-placed"
  end

  test "the notifications panel and history" do
    member = create_user(username: "hornet")
    Notification.record!(user: member, kind: :coins, title: "Your balance went down by 12 coins",
                         body: "Duplicate payout.", path: "/home")
    Notification.record!(user: member, kind: :campaign, title: "You finished a step on Greenpath",
                         body: "Ship a project with a devlog.", path: "/home")
    sign_in_dark member

    visit overview_path
    find("[aria-label^='Notifications']").click
    assert_text "You finished a step on Greenpath"
    shoot "notifications-panel"

    click_on "See all notifications"
    assert_text "Duplicate payout."
    shoot "notifications-history"
  end

  test "the ship dialog, the devlog editor and the deleted devlog flash" do
    maker = connected_user(username: "tiso")
    project = create_project(user: maker, title: "Solar tracker", hackatime_names: %w[thing])
    project.hackatime_links.first.update!(counted_seconds: 8.hours.to_i)
    sign_in_dark maker

    visit project_path(project)
    find("#devlog_body").fill_in with: "Halfway through the inventory screen, the drag and drop still snaps back."
    shoot "project-devlog-box"

    click_on "Ship"
    assert_selector "#ship[open]"
    shoot "ship-dialog"

    devlog = create_devlog(project)
    visit edit_project_devlog_path(project, devlog)
    shoot "devlog-edit"

    accept_confirm { click_on "Delete devlog" }
    assert_text "Devlog deleted."
    shoot "flash-devlog-deleted"
  end

  test "map chat and the fishing spot" do
    sign_in_dark create_veteran(username: "ash")

    visit overview_path
    assert_selector ".overview--explored"
    sleep 1
    page.execute_script(<<~JS)
      const stage = document.querySelector('.overview__stage')
      const box = stage.getBoundingClientRect()
      stage.dispatchEvent(new PointerEvent('pointermove', {
        clientX: box.left + box.width / 2, clientY: box.top + box.height / 2, bubbles: true, pointerType: 'mouse'
      }))
    JS
    find("body").send_keys("t")
    find(".map-chat__input").send_keys("hello there")
    shoot "map-chat"

    visit "/map/fishing"
    assert_selector ".map-panel[data-region=fishing]", text: "The jetty"
    assert_selector ".fishing-spot", visible: :visible
    shoot "fishing-spot"

    mouse = page.driver.browser.action
    stage = find(".fishing-spot__water")
    mouse.move_to(stage.native, 0, 0).click_and_hold.perform
    sleep 0.5
    mouse.release.perform
    assert_text "Waiting for a bite"
    shoot "fishing-waiting"
  end

  test "circuits, invites and the college page" do
    ada = connected_user(name: "Ada", username: "ada")
    bex = connected_user(name: "Bex", username: "bex")
    sign_in_dark ada

    visit circuit_path
    shoot "circuit-empty"

    create_circuit(ada, bex)
    visit circuit_path
    assert_selector ".circuit-ring__node", count: 2
    shoot "circuit-ring"

    visit college_path
    shoot_forced_light "college"

    visit invite_path("bex")
    shoot_forced_light "invite"
  end

  private

  def sign_in_dark(user)
    sign_in_as user
    page.execute_script("localStorage.setItem('keep:transitions', 'off')")
    set_dark_cookie
    user
  end

  def set_dark_cookie
    execute_script("document.cookie = 'theme=dark; path=/'")
  end

  def shoot(name)
    assert_equal "dark", evaluate_script("document.documentElement.getAttribute('data-theme')"), "#{name} is not dark"
    screenshot "dark-member/#{name}"
  end

  def shoot_forced_light(name)
    assert_equal "light", evaluate_script("document.documentElement.getAttribute('data-theme')"), "#{name} is not forced light"
    screenshot "dark-member/#{name}-forced-light"
  end

  def shop_item(name, hours:)
    item = ShopItem.create!(name: name, tier: :small, kind: :fun, description: "A #{name.downcase} for the road.")
    item.image.attach(screenshot_upload)
    item.save!
    item.shop_item_regions.create!(region: :usa, hours: hours)
    item
  end
end
