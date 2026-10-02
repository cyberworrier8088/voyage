# frozen_string_literal: true

class MapWeatherChannel < ApplicationCable::Channel
  STREAM = "map_weather"

  def self.broadcast_current
    kind = MapWeather.current
    ActionCable.server.broadcast(STREAM, { key: kind.key, label: kind.label, emoji: kind.emoji })
  end

  def subscribed
    stream_from STREAM
  end
end
