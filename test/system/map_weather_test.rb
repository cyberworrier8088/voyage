# frozen_string_literal: true

require "application_system_test_case"

class MapWeatherTest < ApplicationSystemTestCase
  setup do
    @ash = sign_in_as(create_veteran(name: "Ash", email: "ash@example.com", username: "ash"))
  end

  test "an admin sets the weather everyone sees, then hands it back to the rotation" do
    @ash.update!(role: :admin)
    visit admin_config_path
    select "Snow", from: "Weather"
    click_button "Save weather"
    assert_text "Settings saved."
    assert_text "Snow on the map right now."
    screenshot("map_weather/admin_config")

    visit overview_path
    assert_selector ".menu-bar .map-weather__chip", text: "Snow"
    assert_selector ".overview__stage.map-weather--snow"

    visit admin_config_path
    select "Automatic", from: "Weather"
    click_button "Save weather"
    assert_text "(automatic)"
    assert_nil Setting.current.map_weather
    assert_equal "map_weather", AdminAction.where(action: "settings.updated").last.details.keys.sole
  end

  test "a map left open changes weather when an admin sets it" do
    visit overview_path(weather: "clear")
    assert_selector ".menu-bar .map-weather__chip", text: "Clear skies"
    sleep 1

    using_session(:admin) do
      sign_in_as(create_user(admin: true, email: "admin@example.com"))
      visit admin_config_path
      select "Thunderstorm", from: "Weather"
      click_button "Save weather"
      assert_text "Settings saved."
    end

    assert_selector ".menu-bar .map-weather__chip", text: "Thunderstorm", wait: 5
    assert_selector ".overview__stage.map-weather--storm"
    assert_no_selector ".overview__stage.map-weather--clear"
    screenshot("map_weather/live_change")
  end

  test "the map shows the weather it names and draws its particles" do
    MapWeather::KINDS.each do |kind|
      visit overview_path(weather: kind.key)
      assert_selector ".menu-bar .map-weather__chip", text: kind.label
      assert_selector ".overview__stage.map-weather--#{kind.key}"

      sleep 0.5
      drawn = page.evaluate_script(<<~JS)
        (() => {
          const canvas = document.querySelector('.map-weather')
          const pixels = canvas.getContext('2d').getImageData(0, 0, canvas.width, canvas.height).data
          let count = 0
          for (let i = 3; i < pixels.length; i += 4) if (pixels[i] > 0) count++
          return count
        })()
      JS
      assert_operator drawn, :>, 0, "#{kind.key} drew nothing on the weather canvas"
      screenshot("map_weather/#{kind.key}")
    end
  end

  test "an unknown weather falls back to the current weather" do
    travel_to Time.zone.local(2026, 10, 2, 12, 0) do
      visit overview_path(weather: "lava")
      assert_selector ".map-weather__chip", text: MapWeather.current.label
    end
  end
end
