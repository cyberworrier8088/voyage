# frozen_string_literal: true

require "application_system_test_case"

# Regression tests for the findings in docs/audits/ux-edge-cases.md. Each one drives the page in
# headless Chrome at the viewport that showed the defect and saves a screenshot under
# tmp/screenshots/ux-edge-cases.
class UxEdgeCasesTest < ApplicationSystemTestCase
  driven_by :selenium, using: :headless_chrome, options: { name: :edge_cases_chrome }

  LONG_TITLE = "Automated greenhouse monitoring with ESP32, MQTT, Grafana dashboards and a long-running " \
               "https://github.com/aleksandra-wisniewska-kowalczyk/greenhouse-monitoring-system"

  setup do
    @maker = create_veteran(name: "Aleksandra Wiśniewska-Kowalczyk", username: "aleksandra-wisniewska-kowal2")
    @project = create_shipped_project(user: @maker, title: LONG_TITLE.first(120))
    12.times do |i|
      Notification.record!(user: @maker, kind: :comment, title: "#{@maker.name} commented on #{@project.title} #{i}",
                           body: "Nice work " * 30, path: "/projects/#{@project.id}")
    end
  end

  test "a title with a long url wraps instead of widening the page on a phone" do
    set_viewport(375, 667)
    sign_in_as @maker
    visit edit_project_path(@project)
    shoot "long-title/edit-phone"
    assert_no_page_overflow

    sign_in_as create_user(name: "Elderbug", admin: true)
    visit review_project_path(@project)
    shoot "long-title/review-phone"
    assert_no_page_overflow
  end

  test "the notifications panel scrolls inside itself on a tablet" do
    set_viewport(768, 1024)
    sign_in_as @maker
    visit shop_path
    find("button[data-panel='alerts']").click
    panel = find(".menu-panel[data-panel='alerts']:not([hidden])")
    shoot "notifications/tablet-portrait"
    bottom = page.evaluate_script("arguments[0].getBoundingClientRect().bottom", panel)
    assert_operator bottom, :<=, 1024, "panel bottom #{bottom} is past the viewport"
    scrollable = page.evaluate_script("(() => { const s = arguments[0].querySelector('.plate-scroll'); return s.scrollHeight > s.clientHeight })()", panel)
    assert scrollable, "the panel body does not scroll"

    set_viewport(1024, 768)
    bottom = page.evaluate_script("arguments[0].getBoundingClientRect().bottom", panel)
    shoot "notifications/tablet-landscape"
    assert_operator bottom, :<=, 768, "panel bottom #{bottom} is past the viewport"
  end

  test "the page behind an open dialog does not scroll" do
    set_viewport(768, 1024)
    maker = connected_user
    project = create_project(user: maker)
    create_devlog(project, body: ("Progress. " * 150).first(2000))
    create_devlog(project, body: ("More progress. " * 150).first(2000))
    sign_in_as maker
    visit project_path(project)
    click_on "Ship"
    assert_selector "#ship[open]"
    3.times do
      page.driver.browser.execute_cdp("Input.dispatchMouseEvent", type: "mouseWheel", x: 40, y: 900, deltaX: 0, deltaY: 400)
      sleep 0.2
    end
    shoot "dialog-scroll/ship-tablet"
    assert_equal 0, page.evaluate_script("window.scrollY"), "the page scrolled behind the dialog"
  end

  test "a field error after a phone submit is focused and in view" do
    set_viewport(375, 667)
    sign_in_as @maker
    visit new_project_path(idea: "yes")
    fill_in "project[title]", with: "Lantern"
    fill_in "project[description]", with: "A light for the dark."
    fill_in "project[repo_url]", with: "not a url"
    click_on "Create project"
    assert_selector "[aria-invalid=true]"
    assert_equal "project[repo_url]", page.evaluate_script("document.activeElement.name"), "the invalid field is not focused"
    sleep 0.3
    hit = page.evaluate_script("(() => { const f = document.activeElement; const r = f.getBoundingClientRect(); const top = document.elementFromPoint(r.left + 10, r.top + r.height / 2); return [r.top, r.bottom, f === top] })()")
    assert hit[0] >= 0 && hit[1] <= 667 && hit[2], "the invalid field is at #{hit[0..1].inspect} and #{hit[2] ? 'visible' : 'covered'}"
    shoot "field-error/new-project-phone"
  end

  test "the landing email field keeps a usable width on a tablet" do
    set_viewport(768, 1024)
    visit root_path
    shoot "landing-ticket/tablet-portrait"
    width = page.evaluate_script("document.querySelector('.landing-ticket__field').getBoundingClientRect().width")
    assert_operator width, :>=, 192, "the email field is #{width}px wide"

    set_viewport(375, 667)
    shoot "landing-ticket/phone"
    height = page.evaluate_script("document.querySelector('.landing-ticket__field').getBoundingClientRect().height")
    assert_operator height, :<=, 60, "the email field is #{height}px tall on a phone"
  end

  test "closing the settings panel with Done returns focus to the cog" do
    set_viewport(1440, 900)
    sign_in_as @maker
    visit shop_path
    find("button[data-panel='settings']").click
    assert_selector ".menu-panel[data-panel='settings']:not([hidden])"
    within(".menu-panel[data-panel='settings']") { click_on "Done" }
    assert_no_selector ".menu-panel[data-panel='settings']:not([hidden])"
    shoot "settings-done/desktop"
    assert_equal "settings", page.evaluate_script("document.activeElement.dataset.panel"), "focus is on #{page.evaluate_script('document.activeElement.tagName')}"
  end

  test "the circuit help bubble stays inside the viewport" do
    sign_in_as @maker
    { "phone" => [ 375, 667 ], "desktop" => [ 1440, 900 ] }.each do |device, (w, h)|
      set_viewport(w, h)
      visit circuit_path
      find("button[aria-label='How circuits work']").click
      assert_selector ".hint.is-open #hint-circuit"
      shoot "circuit-hint/#{device}"
      box = page.evaluate_script("(() => { const r = document.getElementById('hint-circuit').getBoundingClientRect(); return [r.top, r.bottom, r.left, r.right].map(Math.round) })()")
      assert box[0] >= 0 && box[1] <= h && box[2] >= 0 && box[3] <= w, "#{device}: bubble at top #{box[0]} bottom #{box[1]} left #{box[2]} right #{box[3]} in #{w}x#{h}"
    end
  end

  test "the review preview does not open with an empty message" do
    set_viewport(375, 667)
    sign_in_as create_user(name: "Elderbug", admin: true)
    visit review_project_path(@project, review_kind: "reject")
    click_on "Reject"
    shoot "review-empty-message/phone"
    assert_no_selector "#review-preview[open]"
    assert_equal "review_decision[message]", page.evaluate_script("document.activeElement.name"), "the message field is not focused"
    assert_equal "submitted", @project.reload.status
  end

  private

  def set_viewport(width, height)
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width:, height:, deviceScaleFactor: 1, mobile: width < 1100)
  end

  def shoot(key)
    settle_the_screen
    file = Rails.root.join("tmp/screenshots/ux-edge-cases/#{key}.png")
    FileUtils.mkdir_p(file.dirname)
    shot = page.driver.browser.execute_cdp("Page.captureScreenshot", fromSurface: true)
    File.binwrite(file, Base64.decode64(shot["data"]))
  end

  def assert_no_page_overflow
    widths = page.evaluate_script("[document.documentElement.scrollWidth, document.documentElement.clientWidth]")
    assert_operator widths[0], :<=, widths[1], "page is #{widths[0]}px wide in a #{widths[1]}px viewport"
  end
end
