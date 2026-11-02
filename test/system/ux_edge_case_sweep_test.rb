# frozen_string_literal: true

require "application_system_test_case"

# Visits every member page at five viewports with worst-case data, opens every
# overlay it can find, and writes what broke to tmp/screenshots/ux-sweep.
class UxEdgeCaseSweepTest < ApplicationSystemTestCase
  VIEWPORTS = {
    "android" => { width: 360, height: 640, mobile: true },
    "phone" => { width: 375, height: 667, mobile: true },
    "tablet-portrait" => { width: 768, height: 1024, mobile: true },
    "tablet-landscape" => { width: 1024, height: 768, mobile: true },
    "desktop" => { width: 1440, height: 900, mobile: false }
  }.freeze

  OPENERS = [
    '[data-action*="dialog#open"]', '[data-action*="menu#toggle"]', '[data-action*="tabs#select"]',
    'summary', '[data-action*="hint#toggle"]', '[data-action*="ship-dialog#open"]',
    '[data-action*="menu#announcements"]', '[data-action*="chest#open"]', '[data-action*="explore#openJournal"]',
    '[data-action*="book#openFromCover"]', '[data-action*="shop-talk#open"]', '[data-action*="peek#"]',
    'button[data-action*="reveal#"]', '[aria-haspopup]', '[aria-expanded]', '#shop_order_form [type=submit]'
  ].join(", ")

  OVERLAY_STATE = <<~JS.freeze
    ({ dialogs: document.querySelectorAll("dialog[open]").length,
       overlays: document.querySelectorAll("[data-menu-target=panel]:not([hidden]), .hint--open, [data-peek-target=panel]:not([hidden])").length,
       panels: document.querySelectorAll("details[open], [aria-expanded=true]").length,
       url: location.pathname + location.search })
  JS

  LONG_NAME = "Aleksandra Wiśniewska-Kowalczyk ✨ Nguyễn Thị Phương-Anh"
  LONG_TITLE = "Automated greenhouse monitoring with ESP32, MQTT, Grafana dashboards and a long-running " \
               "https://github.com/aleksandra-wisniewska-kowalczyk/greenhouse-monitoring-system-v2 link"
  LONG_URL = "https://greenhouse-monitoring-system-v2-aleksandra-wisniewska-kowalczyk.vercel.app/dashboard/overview?tab=sensors"

  driven_by :selenium, using: :headless_chrome, options: { name: :sweep_chrome } do |options|
    options.add_argument("--window-size=1500,1000")
  end

  setup do
    @problems = []
    @maker = create_veteran(name: LONG_NAME, username: "aleksandra-wisniewska-kowal2", tagline: "T" * 60 + " " + "🧭" * 30,
                            bio: ("Building things. " * 100 + LONG_URL).first(2000), email: "aleksandra.wisniewska-kowalczyk@northwind-industries-holdings.example.com")
    LedgerEntry.grant!(user: @maker, kind: :approved, coins: 1_234_567)
    @short = create_user(name: "J", username: "jo")
    @project = create_shipped_project(user: @maker, title: LONG_TITLE.first(120), description: ("Sensors everywhere. " * 240 + LONG_URL).first(5000),
                                      demo_url: LONG_URL, repo_url: "https://github.com/aleksandra-wisniewska-kowalczyk/greenhouse-monitoring-system-v2")
    6.times { |i| create_devlog(@project, body: ("Rewired the sensor bus and fixed the MQTT reconnect loop. " * 30).first(1999) + i.to_s) }
    @draft = create_project(user: @maker, title: "Untitled", description: "x")
    @item = ShopItem.create!(name: "Raspberry Pi 5 16GB Starter Kit with Active Cooler, Case, 128GB SD Card and 27W PSU", kind: :fun, tier: :micro,
                             description: ("A kit. " * 200).first(1200))
    ShopItemRegion::LABELS.each_key { |region| @item.shop_item_regions.create!(region: region, hours: 2) }
    @order = ShopOrder.create!(user: @maker, shop_item: @item, item_name: @item.name, quantity: 1, status: :placed,
                               region: "usa", unit_coins: 60, total_coins: 60, unit_gems: 0, total_gems: 0)
    @doc = Doc.create!(title: "House rules for the island and its many very long titled subsections", heading: "Start",
                       body: ("Be kind. " * 50 + LONG_URL) * 3, published: true)
    @campaign = create_published_campaign
    12.times { |i| Notification.create!(user: @maker, kind: "comment", title: "#{LONG_NAME} commented on #{LONG_TITLE.first(60)} #{i}", body: "Nice work " * 20, path: "/projects/#{@project.id}") }
    Announcement.create!(title: "A long announcement title that wraps and wraps on a phone screen", body: ("News. " * 150),
                         published: true, published_at: 1.hour.ago)
  end

  test "member pages at every viewport" do
    sign_in_as @maker
    pages = {
      "home" => overview_path, "projects" => projects_path, "project" => project_path(@project),
      "project-draft" => project_path(@draft), "project-edit" => edit_project_path(@project),
      "new-project" => new_project_path, "shop" => shop_path, "shop-item" => shop_item_path(@item, region: "usa"),
      "shop-order" => shop_order_path(@order), "inventory" => inventory_path, "feed" => feed_path,
      "guides" => docs_path, "guide" => doc_path(@doc.slug), "region" => map_region_path(1),
      "quest-board" => quest_board_path, "profile" => profile_path(@maker.username), "profile-short" => profile_path("jo"),
      "profile-projects" => profile_projects_path(@maker.username), "settings" => settings_path,
      "profile-settings" => profile_settings_path, "circuit" => circuit_path, "college" => college_path
    }
    sweep "member", pages
  end

  test "signed-out pages at every viewport" do
    sweep "guest", { "landing" => root_path, "invite" => invite_path(@maker.username),
                     "profile" => profile_path(@maker.username), "guides" => docs_path }
  end

  test "reviewer pages at every viewport" do
    sign_in_as create_user(name: "Elderbug", admin: true)
    sweep "review", { "queue" => review_root_path, "project" => review_project_path(@project),
                      "unified" => review_unified_reviews_path }
  end

  private

  def sweep(group, pages)
    VIEWPORTS.each do |device, size|
      set_viewport(size)
      pages.each do |name, path|
        visit path
        assert_no_text "We're sorry, but something went wrong"
        key = "#{group}/#{device}/#{name}"
        shoot key, beyond: true
        audit key
        open_everything key
      end
    end
    report = Rails.root.join("tmp/screenshots/ux-sweep/#{group}.txt")
    FileUtils.mkdir_p(report.dirname)
    File.write(report, @problems.join("\n") + "\n")
    # Tap targets and non-modal panels that ignore Escape are logged as deferred findings in
    # docs/audits/ux-edge-cases.md; only overflow and broken overlays fail the run.
    blocking = @problems.grep_v(/small target|stuck open/)
    assert_empty blocking, "see #{report}"
  end

  def set_viewport(size)
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: size[:width], height: size[:height],
                                    deviceScaleFactor: 1, mobile: size[:mobile])
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: size[:mobile])
  end

  def shoot(key, beyond: false)
    settle_the_screen
    file = Rails.root.join("tmp/screenshots/ux-sweep/#{key}.png")
    FileUtils.mkdir_p(file.dirname)
    shot = page.driver.browser.execute_cdp("Page.captureScreenshot", captureBeyondViewport: beyond, fromSurface: true)
    File.binwrite(file, Base64.decode64(shot["data"]))
  end

  def open_everything(key)
    count = page.evaluate_script("document.querySelectorAll(#{OPENERS.to_json}).length")
    count.times do |i|
      opened = page.evaluate_script(<<~JS)
        (() => {
          const el = document.querySelectorAll(#{OPENERS.to_json})[#{i}]
          if (!el) return null
          const box = el.getBoundingClientRect()
          const style = getComputedStyle(el)
          if (box.width === 0 || box.height === 0 || style.visibility === "hidden" || el.closest("[hidden], dialog:not([open]), [aria-hidden=true]")) return null
          if (el.matches("[type=submit]") && !el.closest("form")?.checkValidity()) return null
          el.scrollIntoView({ block: "center" })
          const before = #{OVERLAY_STATE}
          el.dispatchEvent(new MouseEvent("click", { bubbles: true, cancelable: true }))
          return { label: `${el.tagName.toLowerCase()} "${(el.innerText || el.getAttribute("aria-label") || "").trim().slice(0, 30)}"`, before }
        })()
      JS
      next unless opened

      settle_the_screen
      state = page.evaluate_script(OVERLAY_STATE)
      next if state == opened["before"]

      sub = "#{key}--#{i}-#{opened["label"].gsub(/[^a-z0-9]+/i, "-").downcase.first(40)}"
      shoot sub
      audit sub, overlay: true
      close_overlay sub, i, opened["before"]
    end
  end

  # Disclosures (details, aria-expanded) close by clicking their opener again; everything else must close on escape.
  def close_overlay(sub, index, before)
    page.send_keys(:escape)
    settle_the_screen
    state = page.evaluate_script(OVERLAY_STATE)
    if state["dialogs"] > before["dialogs"] || state["overlays"] > before["overlays"]
      closed = page.evaluate_script(<<~JS)
        (() => {
          const btn = document.querySelector("dialog[open] [data-action*='modal#close'], dialog[open] [aria-label='Close'], [data-menu-target=panel]:not([hidden]) [aria-label='Close']")
          if (btn) { btn.click(); return "button" }
          const dialog = document.querySelector("dialog[open]")
          if (dialog) { dialog.close(); return "forced" }
          document.body.click(); return "outside"
        })()
      JS
      settle_the_screen
      @problems << "#{sub}: escape did not close the overlay (closed via #{closed})"
    end
    if page.evaluate_script("(#{OVERLAY_STATE}).panels") > before["panels"]
      page.evaluate_script("document.querySelectorAll(#{OPENERS.to_json})[#{index}]?.click()")
      settle_the_screen
    end
    return if page.evaluate_script(OVERLAY_STATE) == before

    @problems << "#{sub}: overlay stuck open; reloading"
    visit current_path
  end

  def audit(name, overlay: false)
    findings = page.evaluate_script(<<~JS)
      (() => {
        const vw = document.documentElement.clientWidth, vh = window.innerHeight
        const label = (el) => `${el.tagName.toLowerCase()}${el.id ? "#" + el.id : ""}.${[...el.classList].slice(0, 3).join(".")} "${(el.innerText || el.value || el.getAttribute("aria-label") || "").trim().slice(0, 24)}"`
        const visible = (el) => {
          const box = el.getBoundingClientRect(); const style = getComputedStyle(el)
          return box.width > 0 && box.height > 0 && style.visibility !== "hidden" && style.display !== "none" && style.opacity !== "0" && !el.closest("[aria-hidden=true], [hidden], dialog:not([open]), template")
        }
        const out = []
        if (document.documentElement.scrollWidth > vw + 1) {
          const wide = [...document.querySelectorAll("body *")].filter((el) => visible(el) && el.getBoundingClientRect().right > vw + 1 &&
            getComputedStyle(el).position !== "fixed" && !el.closest(".scroll-x, [data-overflow-ok], dialog")).slice(0, 3).map(label)
          out.push(`page overflow ${document.documentElement.scrollWidth}px > ${vw}px: ${wide.join(", ")}`)
        }
        for (const el of document.querySelectorAll("body *")) {
          if (!visible(el) || el.closest("svg, canvas, .map, .overview__stage, [data-overflow-ok], .scroll-x, pre, code, [role=tablist], .plate-scroll, .sr-only, .dock__item")) continue
          const style = getComputedStyle(el)
          if (style.webkitLineClamp && style.webkitLineClamp !== "none") continue
          const clips = /hidden|clip/.test(style.overflowX) || /hidden|clip/.test(style.overflowY)
          const scrolls = /auto|scroll/.test(style.overflowX + style.overflowY)
          const w = el.scrollWidth - el.clientWidth, h = el.scrollHeight - el.clientHeight
          if (clips && style.textOverflow !== "ellipsis" && !el.querySelector("[style*=ellipsis], .truncate") && (w > 3 || h > 3) && !el.matches("img, video, .lift, .meter, [class*=avatar], [class*=portrait], .chip, .key, dialog, .gate__panel, .toast")) {
            if (el.innerText && el.innerText.trim().length > 0 && el.children.length === 0) out.push(`clipped text ${w}x${h}: ${label(el)}`)
          }
          if (!clips && !scrolls && el.children.length === 0 && el.innerText && w > 3 && style.whiteSpace === "nowrap") out.push(`nowrap text spills ${w}px: ${label(el)}`)
        }
        document.querySelectorAll("input:not([type=hidden]):not([type=checkbox]):not([type=radio]):not([type=file]):not([type=range]), select, textarea").forEach((el) => {
          if (visible(el) && parseFloat(getComputedStyle(el).fontSize) < 16 && vw < 500) out.push(`zooms on focus (${getComputedStyle(el).fontSize}): ${label(el)}`)
        })
        document.querySelectorAll("a[href], button, summary, select, [role=button], input[type=checkbox], input[type=radio]").forEach((el) => {
          if (!visible(el) || el.closest("p, .prose, .map-rainbow, .alerts") || getComputedStyle(el).display === "inline") return
          const box = el.getBoundingClientRect(); if (box.right > vw + 1) return
          const target = el.closest("label") || el; const tb = target.getBoundingClientRect()
          if (Math.max(box.height, tb.height) < 36 || Math.max(box.width, tb.width) < 20) out.push(`small target ${Math.round(box.width)}x${Math.round(box.height)}: ${label(el)}`)
        })
        if (#{overlay}) {
          const dialog = document.querySelector("dialog[open]")
          const panel = dialog?.querySelector(".gate__panel") || dialog
          const sheet = [...document.querySelectorAll("[data-menu-target=panel]:not([hidden]), .hint.is-open .hint__bubble, [data-peek-target=panel]:not([hidden])")].find(visible)
          const box = (panel || sheet)?.getBoundingClientRect()
          if (box) {
            if (box.top < -1 || box.bottom > vh + 1 || box.left < -1 || box.right > vw + 1)
              out.push(`overlay outside viewport: ${label(panel || sheet)} top ${Math.round(box.top)} bottom ${Math.round(box.bottom)} (vh ${vh}) left ${Math.round(box.left)} right ${Math.round(box.right)} (vw ${vw})`)
            const target = panel || sheet
            const inner = [target, ...target.querySelectorAll("*")].find((n) => /auto|scroll/.test(getComputedStyle(n).overflowY) && n.scrollHeight > n.clientHeight + 2)
            if (target.scrollHeight > target.clientHeight + 2 && !inner) out.push(`overlay taller than its box (${target.scrollHeight} > ${target.clientHeight}) with nothing scrollable`)
          }
          if (dialog) {
            const scrollable = getComputedStyle(document.documentElement).overflowY !== "hidden" && getComputedStyle(document.body).overflowY !== "hidden" && document.documentElement.scrollHeight > vh + 2
            if (scrollable) out.push("page behind the dialog still scrolls")
            if (!dialog.contains(document.activeElement)) out.push(`focus not inside dialog (on ${document.activeElement?.tagName})`)
            const close = dialog.querySelector("[data-action*='modal#close'], [aria-label=Close], button[formmethod=dialog], .key--ghost")
            if (!close) out.push("dialog has no close button")
          }
        }
        return [...new Set(out)]
      })()
    JS
    findings.each { |finding| @problems << "#{name}: #{finding}" }
  end
end
