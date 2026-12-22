# frozen_string_literal: true

require "application_system_test_case"

class ReducedAnimationTest < ApplicationSystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 1100 ], options: { name: :reduced_animation_chrome }

  setup do
    sign_in_as create_user(username: "quirrel")
  end

  test "low map quality reduces the weather canvas and can be turned off" do
    visit overview_path(weather: "storm")
    assert_selector ".overview--art-ready", visible: :all
    width = evaluate_script("document.querySelector('.map-weather').width")

    open_settings_panel
    check "Low map quality", allow_label_click: true
    assert_equal "on", stored_setting
    assert_operator evaluate_script("document.querySelector('.map-weather').width"), :<, width
    screenshot "reduced-animation/low-map-quality"

    uncheck "Low map quality", allow_label_click: true
    assert_equal width, evaluate_script("document.querySelector('.map-weather').width")
  end

  test "a slow map switches low water quality on, and unticking it keeps it off" do
    visit overview_path
    assert_selector ".overview--art-ready", visible: :all
    assert_nil stored_setting
    full_width = water_width

    page.driver.browser.execute_cdp("Emulation.setCPUThrottlingRate", rate: 20)
    assert eventually(timeout: 40) { stored_setting == "on" }, "the frame sampling never switched low water quality on"
    page.driver.browser.execute_cdp("Emulation.setCPUThrottlingRate", rate: 1)
    assert_not reduced_attribute?
    assert_nil evaluate_script("localStorage.getItem('keep:reduced-animation')")
    assert_operator water_width, :<, full_width

    open_settings_panel
    assert_checked_field "Low map quality", visible: :all
    assert_unchecked_field "Reduced animation", visible: :all
    screenshot "reduced-animation/low-water-quality"

    uncheck "Low map quality", allow_label_click: true
    assert_equal "off", stored_setting
    assert_equal full_width, water_width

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

  test "tbh click numbers stay on screen with reduced animation on" do
    visit map_region_path("tbh")
    execute_script("localStorage.setItem('keep:reduced-animation', 'on')")
    visit map_region_path("tbh")
    assert reduced_attribute?
    assert_selector ".tbh-spot__creature", visible: :visible

    find(".tbh-spot__creature").click
    sleep 0.4
    assert_selector ".tbh-burst", visible: :visible
    assert_equal "1", evaluate_script("getComputedStyle(document.querySelector('.tbh-burst')).opacity")
    screenshot "reduced-animation/tbh-burst"
    assert_no_selector ".tbh-burst", wait: 3
  end

  private

  def stored_setting
    evaluate_script("localStorage.getItem('keep:low-water-quality')")
  end

  def water_width
    evaluate_script("document.querySelector('.map-water').width")
  end

  def reduced_attribute?
    evaluate_script("document.documentElement.hasAttribute('data-reduced-animation')")
  end

  def open_settings_panel
    find("button.band__button[data-panel='settings']").click
    assert_selector ".menu-panel[data-panel='settings']", visible: :visible
  end
end
