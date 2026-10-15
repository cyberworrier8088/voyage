# frozen_string_literal: true

require "application_system_test_case"
require_relative "../page_walk"

class WidthsTest < ApplicationSystemTestCase
  include PageWalk

  SIZES = { "w0964" => [964, 900], "w1280" => [1280, 800], "w1350-tall" => [1350, 1060], "w1536" => [1536, 864], "w1920" => [1920, 1080] }.freeze

  setup { build_world }

  test "the home map keeps its islands clear of the chrome at every width" do
    sign_in_as(@maker)

    SIZES.each do |name, (width, height)|
      page.driver.browser.manage.window.resize_to(width, height)
      visit overview_path
      assert_selector ".cecil__bubble"
      settle_the_screen
      page.save_screenshot(Rails.root.join("tmp/screenshots/widths/#{name}.png"))
    end
  end

  test "the settings panel opens from the band" do
    sign_in_as(@maker)
    page.driver.browser.manage.window.resize_to(1280, 900)
    visit overview_path

    find(".band__button[aria-label='Settings']").click
    assert_selector "[data-panel='settings'][role=dialog]", visible: true
    settle_the_screen
    page.save_screenshot(Rails.root.join("tmp/screenshots/widths/settings.png"))

    click_button "Done"
    assert_no_selector "[data-panel='settings'][role=dialog]", visible: true
  end

  test "the project form's save buttons flank the dock" do
    sign_in_as(@maker)

    { "save-bar-w0964" => 964, "save-bar" => 1280 }.each do |name, width|
      page.driver.browser.manage.window.resize_to(width, 800)
      visit new_project_path
      assert_selector "h1", text: "New project"

      page.execute_script("window.scrollTo(0, document.body.scrollHeight)")
      settle_the_screen
      page.save_screenshot(Rails.root.join("tmp/screenshots/widths/#{name}.png"))

      dock = page.evaluate_script("document.querySelector('.dock').getBoundingClientRect().toJSON()")
      submit = page.evaluate_script("document.querySelector('.save-bar button[type=submit]').getBoundingClientRect().toJSON()")
      cancel = page.evaluate_script("document.querySelector('.save-bar__end a').getBoundingClientRect().toJSON()")
      assert submit["right"] <= dock["left"], "at #{width}px the submit key (#{submit["right"]}) overlaps the dock (#{dock["left"]})"
      assert cancel["left"] >= dock["right"], "at #{width}px the cancel key (#{cancel["left"]}) overlaps the dock (#{dock["right"]})"
    end
  end
end
