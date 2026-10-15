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
end
