# frozen_string_literal: true

require "application_system_test_case"

class LandingThemeTest < ApplicationSystemTestCase
  setup do
    sign_in_as create_user(username: "hornet")
    visit overview_path
    execute_script("document.cookie = 'theme=dark; path=/'")
  end

  test "landing pages stay light when the dark theme is chosen" do
    visit college_path

    assert_equal "light", theme_attribute
    screenshot "theme/college-with-dark-chosen"
  end

  test "back and forward keep each page's own theme" do
    visit overview_path
    turbo_visit college_path
    assert_equal "light", theme_attribute

    page.go_back
    assert_theme "dark"
    page.go_forward
    assert_theme "light"

    visit college_path
    turbo_visit overview_path
    assert_theme "dark"
    page.go_back
    assert_theme "light"
    page.go_forward
    assert_theme "dark"
  end

  test "choosing a theme on a landing page saves it without darkening the page" do
    visit college_path
    find("button.band__button[data-panel='settings']").click
    choose "Light", allow_label_click: true
    choose "Dark", allow_label_click: true

    assert_equal "light", theme_attribute
    assert_includes evaluate_script("document.cookie"), "theme=dark"
  end

  private

  def turbo_visit(path)
    execute_script("Turbo.visit(#{path.to_json})")
    assert_current_path path
  end

  def assert_theme(expected)
    page.document.synchronize(2) do
      actual = theme_attribute
      raise Capybara::ExpectationNotMet, "theme is #{actual.inspect}" unless actual == expected
    end
  end

  def theme_attribute
    evaluate_script("document.documentElement.getAttribute('data-theme')")
  end
end
