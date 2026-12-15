# frozen_string_literal: true

require "application_system_test_case"

class ProjectSheetHoursTest < ApplicationSystemTestCase
  # Firefox won't shrink a window below 500px, so the sizes are emulated in Chrome.
  driven_by :selenium, using: :headless_chrome, options: { name: :project_sheet_hours_chrome }

  teardown { page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride") }

  def viewport(width, height, mobile: false)
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride",
                                    width: width, height: height, deviceScaleFactor: 1, mobile: mobile)
  end

  test "the owner reaches every Hackatime row by scrolling the page on a laptop-height window" do
    user = connected_user(username: "marlow")
    project = create_project(user: user, title: "Tide clock", hackatime_names: %w[tide-clock-web tide-clock-firmware])
    stub_hackatime_for(project)
    sign_in_as(user)

    viewport(1280, 600)
    visit project_path(project)
    sheet_height = -> { page.evaluate_script("document.querySelector('.project-sheet').scrollHeight") }
    closed_height = sheet_height.call
    find(".hours-detail summary", text: "Hours detail").click
    assert_selector ".hours-detail li", count: 2
    assert_no_selector ".project-sheet .hours-detail"
    assert_equal closed_height, sheet_height.call, "opening Hours detail does not grow the sticky sheet"

    page.execute_script(<<~JS)
      const row = document.querySelector(".hours-detail li:last-child").getBoundingClientRect();
      window.scrollTo(0, window.scrollY + row.bottom - window.innerHeight / 2);
    JS
    visible = page.evaluate_script(<<~JS)
      (() => {
        const row = document.querySelector(".hours-detail li:last-child");
        const rect = row.getBoundingClientRect();
        const hit = document.elementFromPoint(rect.left + rect.width / 2, rect.top + rect.height / 2);
        return rect.top >= 0 && rect.bottom <= window.innerHeight && row.contains(hit);
      })()
    JS
    assert visible, "the last Hackatime row is on screen after scrolling the window"
    screenshot "project-sheet-hours/1280x600"

    viewport(1920, 950)
    visit project_path(project)
    find(".hours-detail summary", text: "Hours detail").click
    screenshot "project-sheet-hours/1920x950"

    viewport(390, 844, mobile: true)
    visit project_path(project)
    find(".hours-detail summary", text: "Hours detail").click
    assert_operator find(".hours-detail").rect.y, :>, find(".project-sheet").rect.y
    page.execute_script("window.scrollTo(0, window.scrollY + document.querySelector('.hours-detail').getBoundingClientRect().top - 300)")
    screenshot "project-sheet-hours/390x844"
  end

  DESKTOP_SIZES = [ [ 1280, 600 ], [ 1366, 650 ], [ 1536, 730 ], [ 1920, 950 ] ].freeze

  ACTIONS_ON_SCREEN = <<~JS
    (() => {
      const dockTop = document.querySelector(".dock").getBoundingClientRect().top;
      return [...document.querySelectorAll(".project-head__actions > *")].map((key) => {
        const rect = key.getBoundingClientRect();
        const hit = document.elementFromPoint(rect.left + rect.width / 2, rect.top + rect.height / 2);
        return { text: key.textContent.trim(), ok: rect.top >= 0 && rect.bottom <= dockTop && key.contains(hit) };
      });
    })()
  JS

  SHEET_SCROLLS = "(() => { const s = document.querySelector('.project-sheet'); return s.scrollHeight > s.clientHeight; })()"

  test "Ship and the other actions are on screen on load at every desktop size" do
    user = connected_user(username: "welsey")
    project = create_project(user: user, title: "Pocket Voyagers",
                             description: "Summon little voyagers to hang out with you on any website you like. " \
                                          "They wander around, chat with each other and nap on long pages.")
    4.times { |i| create_devlog(project, body: "Devlog #{i}. " + ("Animations got a lot better this week. " * 12)) }
    stub_hackatime_for(project)
    sign_in_as(user)

    DESKTOP_SIZES.each do |width, height|
      viewport(width, height)
      visit project_path(project)
      assert_selector ".project-ship", text: "Ship"
      keys = page.evaluate_script(ACTIONS_ON_SCREEN)
      assert_operator keys.size, :>=, 3
      keys.each { |key| assert key["ok"], "#{key['text']} is fully on screen on load at #{width}x#{height}" }
      assert_not page.evaluate_script(SHEET_SCROLLS), "the sheet does not scroll inside itself at #{width}x#{height}"
      screenshot "project-sheet-hours/actions-#{width}x#{height}"
    end

    shot = find(".project-sheet__shot").rect
    assert_in_delta shot.width * 10 / 16, shot.height, 1, "the screenshot keeps 16:10 on a tall window"
    sheet_top = "document.querySelector('.project-sheet').getBoundingClientRect().top"
    page.execute_script("window.scrollTo(0, 100)")
    top = page.evaluate_script(sheet_top)
    page.execute_script("window.scrollTo(0, 400)")
    assert_equal 400, page.evaluate_script("Math.round(window.scrollY)")
    assert_in_delta top, page.evaluate_script(sheet_top), 1, "the sheet stays put on a tall window"
  end

  test "the public view sheet does not scroll inside itself on a short window" do
    project = create_shipped_project(user: create_user(username: "welsey"), title: "Pocket Voyagers",
                             description: "Summon little voyagers to hang out with you on any website you like.")
    project.screenshot.purge
    sign_in_as(connected_user)

    viewport(1280, 600)
    visit project_path(project)
    assert_selector ".project-head__title", text: "Pocket Voyagers"
    assert_not page.evaluate_script(SHEET_SCROLLS)
    page.evaluate_script(ACTIONS_ON_SCREEN).each { |key| assert key["ok"], "#{key['text']} is fully on screen on load" }
    screenshot "project-sheet-hours/public-1280x600"
  end
end
