# frozen_string_literal: true

require "application_system_test_case"

class MobileSweepTest < ApplicationSystemTestCase
  MIN_TARGET = 36

  driven_by :selenium, using: :headless_chrome, options: { name: :mobile_chrome } do |options|
    options.add_emulation(device_metrics: { width: MobileViewport::WIDTH, height: MobileViewport::HEIGHT,
                                            pixelRatio: 2, touch: true, mobile: true })
  end

  setup do
    @problems = []
    @maker = create_veteran(username: "cornifer", name: "Cornifer")
    @project = create_shipped_project(user: @maker, title: "Map Inks")
    create_devlog(@project)
    @item = ShopItem.create!(name: "Pocket Lantern", kind: :fun, tier: :micro, description: "A small lantern.")
    ShopItemRegion::LABELS.each_key { |region| @item.shop_item_regions.create!(region: region, hours: 2) }
    @order = ShopOrder.create!(user: @maker, shop_item: @item, item_name: @item.name, quantity: 1, status: :placed,
                               region: "usa", unit_coins: 60, total_coins: 60, unit_gems: 0, total_gems: 0)
    @doc = Doc.create!(title: "House rules", heading: "Start", body: "Be kind.", published: true)
    @campaign = create_published_campaign
  end

  test "member pages work at phone width" do
    sign_in_as @maker
    sweep "member", {
      "home" => overview_path,
      "projects" => projects_path,
      "project" => project_path(@project),
      "project-edit" => edit_project_path(@project),
      "new-project" => new_project_path,
      "shop" => shop_path,
      "shop-item" => shop_item_path(@item, region: "usa"),
      "shop-order" => shop_order_path(@order),
      "inventory" => inventory_path,
      "feed" => feed_path,
      "guides" => docs_path,
      "guide" => doc_path(@doc.slug),
      "map" => map_path,
      "quest-board" => quest_board_path,
      "profile" => profile_path("cornifer"),
      "settings" => settings_path,
      "profile-settings" => profile_settings_path
    }
  end

  test "review and fulfilment pages work at phone width" do
    sign_in_as create_user(name: "Elderbug", admin: true)
    sweep "review", {
      "review" => review_root_path,
      "review-project" => review_project_path(@project),
      "unified-reviews" => review_unified_reviews_path,
      "fulfilment" => fulfilment_root_path,
      "fulfilment-order" => fulfilment_order_path(@order)
    }
  end

  test "admin pages work at phone width" do
    sign_in_as create_user(name: "Elderbug", admin: true)
    sweep "admin", {
      "dashboard" => admin_root_path,
      "users" => admin_users_path,
      "user" => admin_user_path(@maker),
      "user-edit" => edit_admin_user_path(@maker),
      "projects" => admin_projects_path,
      "project" => admin_project_path(@project),
      "project-edit" => edit_admin_project_path(@project),
      "items" => admin_shop_items_path,
      "item" => admin_shop_item_path(@item),
      "item-edit" => edit_admin_shop_item_path(@item),
      "item-new" => new_admin_shop_item_path,
      "orders" => admin_shop_orders_path,
      "campaigns" => admin_campaigns_path,
      "campaign" => admin_campaign_path(@campaign),
      "campaign-edit" => edit_admin_campaign_path(@campaign),
      "circuits" => admin_circuits_path,
      "docs" => admin_docs_path,
      "doc-edit" => edit_admin_doc_path(@doc),
      "announcements" => admin_announcements_path,
      "announcement-new" => new_admin_announcement_path,
      "config" => admin_config_path,
      "stats" => admin_stats_path,
      "slack-drops" => admin_slack_drops_path,
      "palette" => admin_palette_path
    }
  end

  test "the home map on a phone keeps the guide below the map and opens a tapped region" do
    sign_in_as @maker
    visit overview_path
    assert_selector ".map-label", text: "Quicksand Island"
    stage = find(".overview__stage").rect
    assert_operator find(".journal-open").rect.y, :>=, stage.y + stage.height
    assert_operator find(".cecil__bubble").rect.y, :>=, stage.y + stage.height
    save_phone_screenshot "member/home-map"

    page.execute_script("document.querySelector('a.map-region:not(.map-region--locked)').dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true }))")
    assert_selector ".map-panel", visible: :visible
    assert_no_selector ".cecil", visible: :visible
    assert_no_selector ".map-label", visible: :visible
    save_phone_screenshot "member/home-region"
  end

  private

  def save_phone_screenshot(path)
    settle_the_screen
    file = Rails.root.join("tmp/screenshots/mobile-sweep/#{path}.png")
    FileUtils.mkdir_p(file.dirname)
    shot = page.driver.browser.execute_cdp("Page.captureScreenshot", captureBeyondViewport: true, fromSurface: true)
    File.binwrite(file, Base64.decode64(shot["data"]))
  end

  def sweep(group, pages)
    pages.each do |name, path|
      visit path
      assert_no_text "We're sorry, but something went wrong"
      save_phone_screenshot "#{group}/#{name}"
      audit "#{group}/#{name}"
    end
    report = Rails.root.join("tmp/screenshots/mobile-sweep/#{group}.txt")
    File.write(report, @problems.join("\n") + "\n")
    assert_empty @problems, "see #{report}"
  end

  def audit(name)
    findings = page.evaluate_script(<<~JS)
      (() => {
        const width = document.documentElement.clientWidth
        const label = (el) => `${el.tagName.toLowerCase()}.${[...el.classList].slice(0, 3).join(".")} "${(el.innerText || el.value || el.getAttribute("aria-label") || "").trim().slice(0, 24)}"`
        const visible = (el) => {
          const box = el.getBoundingClientRect()
          const style = getComputedStyle(el)
          return box.width > 0 && box.height > 0 && style.visibility !== "hidden" && !el.closest("[aria-hidden=true], [hidden], dialog:not([open])")
        }
        const out = []
        if (document.documentElement.scrollWidth > width) {
          const wide = [...document.querySelectorAll("body *")].filter((el) => visible(el) &&
            el.getBoundingClientRect().right > width + 1 && getComputedStyle(el).position !== "fixed" &&
            !el.closest(".scroll-x, [data-overflow-ok]")).slice(0, 3).map(label)
          out.push(`overflow ${document.documentElement.scrollWidth}px: ${wide.join(", ")}`)
        }
        document.querySelectorAll("input:not([type=hidden]):not([type=checkbox]):not([type=radio]):not([type=file]), select, textarea").forEach((el) => {
          if (visible(el) && parseFloat(getComputedStyle(el).fontSize) < 16) out.push(`zooms on focus (${getComputedStyle(el).fontSize}): ${label(el)}`)
        })
        document.querySelectorAll("a[href], button, summary, select, [role=button], input[type=checkbox], input[type=radio]").forEach((el) => {
          if (!visible(el) || el.closest("p, .prose, .map-rainbow") || getComputedStyle(el).display === "inline") return
          const box = el.getBoundingClientRect()
          if (box.right > width + 1) return
          const target = el.closest("label") || el
          const tb = target.getBoundingClientRect()
          if (Math.max(box.height, tb.height) < #{MIN_TARGET} || Math.max(box.width, tb.width) < #{MIN_TARGET} - 16)
            out.push(`small target ${Math.round(box.width)}x${Math.round(box.height)}: ${label(el)}`)
        })
        return [...new Set(out)]
      })()
    JS
    findings.each { |finding| @problems << "#{name}: #{finding}" }
  end
end
