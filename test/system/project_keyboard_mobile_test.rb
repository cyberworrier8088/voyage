require "application_system_test_case"

class ProjectKeyboardMobileTest < ApplicationSystemTestCase
  driven_by :selenium, using: :headless_chrome, options: { name: :project_keyboard_chrome }

  test "the save bar moves above the keyboard while editing a project" do
    browser = page.driver.browser
    browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844,
                                                              deviceScaleFactor: 1, mobile: true)
    sign_in_as create_veteran
    visit new_project_path(idea: "yes")

    find("#project_title").click
    execute_script(<<~JS)
      Object.defineProperty(window.visualViewport, "height", { configurable: true, value: window.innerHeight - 300 })
      window.visualViewport.dispatchEvent(new Event("resize"))
    JS
    assert_selector ".project-form[data-keyboard-open]"
    assert_no_selector ".dock", visible: :visible
    assert_operator find(".save-bar").rect.y + find(".save-bar").rect.height, :<=, 545
    screenshot "project-keyboard"

    execute_script("document.activeElement.blur()")
    assert_no_selector ".project-form[data-keyboard-open]"
    assert_selector ".dock", visible: :visible
  ensure
    browser&.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end
end
