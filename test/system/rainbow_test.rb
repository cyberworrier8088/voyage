# frozen_string_literal: true

require "application_system_test_case"

class RainbowTest < ApplicationSystemTestCase
  setup do
    @ash = sign_in_as(create_veteran(name: "Ash", email: "ash@example.com", username: "ash"))
  end

  test "a rainbow spans the top islets and its pot pays 8 coins once" do
    Setting.current.update!(map_weather: "rainbow")
    visit overview_path
    assert_selector ".band .map-weather__chip", text: "Rainbow"
    assert_selector ".map-rainbow", visible: true

    pot = find("button.map-rainbow__pot", visible: true)
    pot.hover
    sleep 0.3
    screenshot("map_weather/rainbow_hover")

    coins = @ash.coins
    pot.click
    assert_text "You found 8 coins in the pot of gold!"
    assert_equal coins + 8, @ash.reload.coins
    assert_selector "button.map-rainbow__pot[disabled]", visible: true
    screenshot("map_weather/rainbow_claimed")
  end

  test "the rainbow and pot stay hidden in other weather" do
    Setting.current.update!(map_weather: "clear")
    visit overview_path
    assert_no_selector ".map-rainbow", visible: true
    assert_no_selector "button.map-rainbow__pot", visible: true
  end
end
