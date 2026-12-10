# frozen_string_literal: true

require "application_system_test_case"

class ThemeTest < ApplicationSystemTestCase
  DARK_GROUND = "rgb(23, 13, 39)"
  LIGHT_GROUND = "rgb(243, 238, 219)"

  setup do
    sign_in_as create_user(username: "hornet")
  end

  test "the theme switches from the settings panel at once and is kept across pages" do
    visit overview_path
    assert_nil theme_attribute
    assert_equal LIGHT_GROUND, ground_color

    open_settings_panel
    choose "Dark", allow_label_click: true
    assert_equal "dark", theme_attribute
    assert_equal DARK_GROUND, ground_color
    screenshot "theme/settings-panel-dark"

    visit settings_path
    assert_equal "dark", theme_attribute
    assert_equal DARK_GROUND, ground_color
    within("main") { assert_checked_field "Dark", visible: :all }
    click_on "Notifications and playback"
    screenshot "theme/settings-page-dark"

    within("main") { choose "Light", allow_label_click: true }
    assert_equal "light", theme_attribute
    assert_equal LIGHT_GROUND, ground_color

    within("main") { choose "System", allow_label_click: true }
    assert_nil theme_attribute
    visit settings_path
    assert_nil theme_attribute
    within("main") { assert_checked_field "System", visible: :all }
  end

  private

  def open_settings_panel
    find("button.band__button[data-panel='settings']").click
    assert_selector ".menu-panel[data-panel='settings']", visible: :visible
  end

  def theme_attribute
    evaluate_script("document.documentElement.getAttribute('data-theme')")
  end

  def ground_color
    evaluate_script("getComputedStyle(document.body).backgroundColor")
  end
end
