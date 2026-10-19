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

  test "the recurring broadcast runs at every slot boundary" do
    config = Rails.application.config_for(:recurring, env: "production")[:broadcast_map_weather]
    task = SolidQueue::RecurringTask.from_configuration(:broadcast_map_weather, **config)
    assert task.valid?, task.errors.full_messages.to_sentence
    assert_equal "MapWeatherChannel.broadcast_current", config[:command]
    assert_equal 0, task.next_time.to_i % MapWeather::SLOT.to_i
  end

  test "saving other settings does not broadcast" do
    Setting.current
    assert_no_broadcasts(MapWeatherChannel::STREAM) do
      Setting.current.update!(locked_message: "hello")
    end
  end
end
