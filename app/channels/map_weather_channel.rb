# frozen_string_literal: true

class MapWeatherChannel < ApplicationCable::Channel
  STREAM = "map_weather"

  def self.broadcast_current
    ActionCable.server.broadcast(STREAM, MapWeather.current.payload)
  end

  def subscribed
    stream_from STREAM
  end
end
