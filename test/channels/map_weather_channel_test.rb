# frozen_string_literal: true

require "test_helper"

class MapWeatherChannelTest < ActionCable::Channel::TestCase
  test "setting the weather broadcasts it, and going back to automatic broadcasts the rotation" do
    assert_broadcast_on(MapWeatherChannel::STREAM, key: "clear", label: "Clear skies", emoji: "☀️",
                                                   night_label: "Starry night", night_emoji: "🌙") do
      Setting.current.update!(map_weather: "clear")
    end

    rotation = MapWeather.rotation
    assert_broadcast_on(MapWeatherChannel::STREAM, rotation.payload) do
      Setting.current.update!(map_weather: "")
    end
  end

  test "the recurring broadcast runs at every slot boundary" do
    config = Rails.application.config_for(:recurring, env: "production")[:broadcast_map_weather]
    task = SolidQueue::RecurringTask.from_configuration(:broadcast_map_weather, **config)
    assert task.valid?, task.errors.full_messages.to_sentence
    assert_equal "MapWeatherChannel.broadcast_current", config[:command]
    assert_equal 0, task.next_time.to_i % MapWeather::SLOT.to_i
  end
end
