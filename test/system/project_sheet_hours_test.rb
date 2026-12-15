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
end
