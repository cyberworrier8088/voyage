# frozen_string_literal: true

require "test_helper"

class MapWeatherChannelTest < ActionCable::Channel::TestCase
  test "setting the weather broadcasts it, and going back to automatic broadcasts the rotation" do
    assert_broadcast_on(MapWeatherChannel::STREAM, key: "snow", label: "Snow", emoji: "❄️") do
      Setting.current.update!(map_weather: "snow")
    end

    rotation = MapWeather.rotation
    assert_broadcast_on(MapWeatherChannel::STREAM, key: rotation.key, label: rotation.label, emoji: rotation.emoji) do
      Setting.current.update!(map_weather: "")
    end
  end

  test "saving other settings does not broadcast" do
    Setting.current
    assert_no_broadcasts(MapWeatherChannel::STREAM) do
      Setting.current.update!(patch_notes: "hello")
    end
  end
end
