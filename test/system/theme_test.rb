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
    assert_selector "meta[name='color-scheme'][content='dark']", visible: :all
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

  test "the top bar button switches between light and dark from the system default" do
    visit overview_path
    assert_nil theme_attribute
    screenshot "theme/toggle-light"

    click_on "Switch theme"
    assert_equal "dark", theme_attribute
    assert_equal DARK_GROUND, ground_color
    screenshot "theme/toggle-dark"

    visit projects_path
    assert_equal "dark", theme_attribute
    click_on "Switch theme"
    assert_equal "light", theme_attribute
    assert_equal LIGHT_GROUND, ground_color
  end

  test "member pages render in the dark theme" do
    member = User.find_by!(username: "hornet")
    project = create_released_project(user: member, title: "Pixel weather station")
    create_devlog(project)

    visit overview_path
    open_settings_panel
    choose "Dark", allow_label_click: true

    {
      "projects" => projects_path, "project" => project_path(project), "feed" => feed_path,
      "shop" => shop_path, "inventory" => inventory_path, "coins" => coins_path,
      "profile" => profile_path(member.username), "settings" => settings_path
    }.each do |name, path|
      visit path
      assert_equal "dark", theme_attribute
      screenshot "theme/dark-#{name}"
    end
  end

  test "admin pages follow the dark theme" do
    sign_in_as create_user(username: "elderbug", admin: true)
    visit admin_root_path
    execute_script("document.cookie = 'theme=dark; path=/'")

    { "dashboard" => admin_root_path, "users" => admin_users_path,
      "projects" => admin_projects_path, "config" => admin_config_path }.each do |name, path|
      visit path
      assert_equal "dark", theme_attribute
      assert_equal DARK_GROUND, ground_color
      screenshot "theme/dark-admin-#{name}"
    end
  end

  test "the map art darkens at night and returns to day colours on switching back" do
    visit overview_path
    assert_selector ".overview--explored"
    assert_map_art_filter "brightness(1)"

    open_settings_panel
    choose "Dark", allow_label_click: true
    assert_map_art_filter "brightness(0.78) saturate(0.9)"
    find("body").send_keys(:escape)
    screenshot "theme/dark-overview"

    open_settings_panel
    choose "Light", allow_label_click: true
    assert_map_art_filter "brightness(1)"
  end

  test "at night the rainbow is a shooting star and its pot is a fallen star that pays out" do
    Setting.current.update!(map_weather: "rainbow")
    visit overview_path
    assert_selector ".overview--explored"
    within("[data-weather-chip]") { assert_text "Rainbow" }
    assert_button "Pot of gold, take the coins"

    open_settings_panel
    choose "Dark", allow_label_click: true
    find("body").send_keys(:escape)
    within("[data-weather-chip]") do
      assert_text "Shooting star"
      assert_no_text "Rainbow"
    end
    assert_no_text "Pot of gold, take the coins"
    screenshot "theme/night-shooting-star"

    click_on "Fallen star, collect the coins"
    assert_text "in the fallen star"
    assert_button "Empty fallen star", disabled: true
  end

  test "every weather shows its day label in light and its night label in dark" do
    visit overview_path
    %w[Light Dark].each do |theme|
      open_settings_panel
      choose theme, allow_label_click: true

      MapWeather::KINDS.each do |kind|
        Setting.current.update!(map_weather: kind.key)
        visit overview_path
        assert_selector ".overview--explored"
        label = theme == "Dark" ? kind.night_label : kind.label
        within("[data-weather-chip]") { assert_text label }
        screenshot "theme/weather-#{theme.downcase}-#{kind.key}"
      end
    end
  end

  private

  # The filter transitions, so the computed value is read until it settles.
  def assert_map_art_filter(expected)
    page.document.synchronize(2) do
      actual = evaluate_script("getComputedStyle(document.querySelector('.map-art')).filter")
      raise Capybara::ExpectationNotMet, "map art filter is #{actual}" unless actual == expected
    end
  end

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
