# frozen_string_literal: true

require "application_system_test_case"

class ReducedAnimationTest < ApplicationSystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 1100 ], options: { name: :reduced_animation_chrome }

  setup do
    sign_in_as create_user(username: "quirrel")
  end

  test "a slow map switches reduced animation on, and unticking it keeps it off" do
    visit overview_path
    assert_selector ".overview--art-ready", visible: :all
    assert_nil stored_setting
    assert_not reduced_attribute?

    page.driver.browser.execute_cdp("Emulation.setCPUThrottlingRate", rate: 20)
    assert eventually(timeout: 40) { stored_setting == "on" }, "the frame sampling never switched reduced animation on"
    page.driver.browser.execute_cdp("Emulation.setCPUThrottlingRate", rate: 1)
    assert reduced_attribute?
    assert_empty evaluate_script("document.querySelector('.map-alert')?.getAnimations() ?? []")

    open_settings_panel
    assert_checked_field "Reduced animation", visible: :all
    screenshot "reduced-animation/switched-on"

    uncheck "Reduced animation", allow_label_click: true
    assert_equal "off", stored_setting
    assert_not reduced_attribute?

    page.driver.browser.execute_cdp("Emulation.setCPUThrottlingRate", rate: 20)
    visit overview_path
    assert_selector ".overview--art-ready", visible: :all
    sleep 8
    page.driver.browser.execute_cdp("Emulation.setCPUThrottlingRate", rate: 1)
    assert_equal "off", stored_setting
  end

  test "an unthrottled map stays animated, with the islet images cropped to their art" do
    visit overview_path
    assert_selector ".overview--art-ready", visible: :all
    sleep 8
    assert_nil stored_setting
    widths = evaluate_script(<<~JS)
      [...document.querySelectorAll(".map-islets")].filter((i) => i.getAttribute("href").includes("-islet"))
        .map((i) => Number(i.getAttribute("width")))
    JS
    assert_operator widths.size, :>=, 2
    assert widths.all? { |w| w < 300 }, "islet images still span the map: #{widths}"
    screenshot "reduced-animation/islets"
  end

  private

  def stored_setting
    evaluate_script("localStorage.getItem('keep:reduced-animation')")
  end

  def reduced_attribute?
    evaluate_script("document.documentElement.hasAttribute('data-reduced-animation')")
  end

  def open_settings_panel
    find("button.band__button[data-panel='settings']").click
    assert_selector ".menu-panel[data-panel='settings']", visible: :visible
  end
end
