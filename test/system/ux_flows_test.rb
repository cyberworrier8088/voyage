# frozen_string_literal: true

require "application_system_test_case"

# Walks character creation, the letter and map, and checkout at phone and tablet sizes,
# checking page overflow and overlay fit at each stop. Screenshots under tmp/screenshots/ux-flows.
class UxFlowsTest < ApplicationSystemTestCase
  driven_by :selenium, using: :headless_chrome, options: { name: :flows_chrome }

  SIZES = { "phone" => [ 375, 667 ], "tablet" => [ 768, 1024 ] }.freeze

  test "a stranger creates a character and reaches the first project on a phone and a tablet" do
    SIZES.each do |device, (w, h)|
      set_viewport(w, h)
      Capybara.reset_sessions!
      set_viewport(w, h)
      visit root_path
      page.execute_script("document.querySelector('.letter').scrollIntoView({ block: 'center' })")
      check_page "#{device}/landing-letter"
      page.execute_script("window.scrollTo(0, 0)")
      within(first(".landing-ticket")) do
        fill_in "Your email", with: "#{device}-stranger@example.com"
        click_button "Start your voyage"
      end
      assert_current_path onboarding_path(step: "character")
      assert_selector ".scene__lines", wait: 10
      check_page "#{device}/character-scene"

      6.times { find(".scene__lines").click }
      check_page "#{device}/character-lines"
      assert_selector "#character", visible: :all, wait: 10
      execute_script(<<~JS)
        document.querySelector("#user_experience_level_experienced").checked = true
        document.getElementById("character").requestSubmit()
      JS
      assert_selector "#accept-quest", visible: :all, wait: 10
      6.times { find(".scene__lines").click }
      check_page "#{device}/offer"
      execute_script('document.getElementById("accept-quest").requestSubmit()')
      assert_selector ".avatar-edit__button", visible: :all, wait: 10
      play_until_ask
      check_page "#{device}/claim"

      find(".avatar-edit__button").click
      assert_selector "#avatar-dialog[open]"
      check_page "#{device}/claim-avatar-dialog", overlay: "#avatar-dialog"
      click_button "Headwear"
      check_page "#{device}/claim-avatar-headwear", overlay: "#avatar-dialog"
      page.send_keys(:escape)
      assert_no_selector "#avatar-dialog[open]"

      fill_in "user[username]", with: "voyager-#{device}"
      click_button "Continue"
      assert_text "Hack Club Auth", wait: 10
      check_page "#{device}/auth-handoff"
    end
  end

  test "a member reads the letter, opens the map and buys an item on a phone and a tablet" do
    item = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun)
    item.shop_item_regions.create!(region: :usa, hours: 1)
    buyer = create_veteran(name: "Cornifer", address_first_name: "Corrin", address_last_name: "Mapwright",
                           address_line_1: "1 Crossroads Way", city: "Dirtmouth", state: "VT",
                           postal_code: "05401", country: "US")

    SIZES.each do |device, (w, h)|
      Capybara.reset_sessions!
      set_viewport(w, h)
      sign_in_as buyer
      visit overview_path
      check_page "#{device}/home"

      visit "/map/1"
      check_page "#{device}/map-region"
      first("button.map-trail__node", minimum: 0)&.click
      check_page "#{device}/map-region-node"

      visit inventory_path
      check_page "#{device}/inventory"

      visit shop_item_path(item, region: "usa")
      check_page "#{device}/shop-item"
      click_on "Purchase"
      assert_selector "#checkout[open]"
      check_page "#{device}/checkout-1", overlay: "#checkout"
      click_on "Ship here"
      check_page "#{device}/checkout-2", overlay: "#checkout"
      click_on "Next"
      check_page "#{device}/checkout-3", overlay: "#checkout"
      page.send_keys(:escape)
      assert_no_selector "#checkout[open]"
    end
  end

  private

  def set_viewport(width, height)
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width:, height:, deviceScaleFactor: 1, mobile: width < 1100)
  end

  def play_until_ask
    assert_selector ".scene__lines", wait: 10
    12.times do
      break if has_selector?(".scene__ask:not([hidden])", wait: 1)

      find(".scene__lines").click
    end
    assert_selector ".scene__ask:not([hidden])"
  end

  def check_page(key, overlay: nil)
    settle_the_screen
    file = Rails.root.join("tmp/screenshots/ux-flows/#{key}.png")
    FileUtils.mkdir_p(file.dirname)
    shot = page.driver.browser.execute_cdp("Page.captureScreenshot", fromSurface: true)
    File.binwrite(file, Base64.decode64(shot["data"]))

    report = page.evaluate_script(<<~JS)
      (() => {
        const out = []
        const vw = document.documentElement.clientWidth, vh = window.innerHeight
        if (document.documentElement.scrollWidth > vw + 1) out.push(`page overflow ${document.documentElement.scrollWidth} > ${vw}`)
        const sel = #{overlay.to_json}
        if (sel) {
          const dialog = document.querySelector(sel)
          const panel = dialog.querySelector(".gate__panel") || dialog
          const r = panel.getBoundingClientRect()
          if (r.top < -1 || r.bottom > vh + 1 || r.left < -1 || r.right > vw + 1) out.push(`overlay outside viewport top ${Math.round(r.top)} bottom ${Math.round(r.bottom)} vh ${vh} left ${Math.round(r.left)} right ${Math.round(r.right)} vw ${vw}`)
          const inner = [panel, ...panel.querySelectorAll("*")].find((n) => /auto|scroll/.test(getComputedStyle(n).overflowY) && n.scrollHeight > n.clientHeight + 2)
          if (panel.scrollHeight > panel.clientHeight + 2 && !inner) out.push(`overlay content ${panel.scrollHeight} taller than its ${panel.clientHeight} box with nothing scrollable`)
          if (!dialog.contains(document.activeElement)) out.push(`focus outside the overlay on ${document.activeElement.tagName}`)
        }
        return out
      })()
    JS
    puts "FLOW #{key}: #{report.inspect}" if report.any?
    assert_empty report, "#{key}: #{report.join('; ')}"
  end
end
