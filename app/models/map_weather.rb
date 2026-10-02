# frozen_string_literal: true

# Everyone on the map sees the same weather: it is picked from the time slot, not per visit.
module MapWeather
  Kind = Data.define(:key, :label, :emoji, :weight)

  KINDS = [
    Kind.new(key: "clear", label: "Clear skies", emoji: "☀️", weight: 4),
    Kind.new(key: "rainbow", label: "Rainbow", emoji: "🌈", weight: 0),
    Kind.new(key: "cloudy", label: "Cloudy", emoji: "☁️", weight: 3),
    Kind.new(key: "rain", label: "Rain", emoji: "🌧️", weight: 3),
    Kind.new(key: "storm", label: "Thunderstorm", emoji: "⛈️", weight: 1),
    Kind.new(key: "snow", label: "Snow", emoji: "❄️", weight: 1)
  ].freeze

  SLOT = 20.minutes
  # One clear slot in this many turns into a rainbow.
  RAINBOW_ODDS = 8

  # An admin's choice in Setting#map_weather holds until it is set back to automatic.
  def self.current(at = Time.current)
    find(Setting.current.map_weather) || rotation(at)
  end

  def self.rotation(at = Time.current)
    random = Random.new(slot(at))
    roll = random.rand(KINDS.sum(&:weight))
    kind = KINDS.find { |k| (roll -= k.weight).negative? }
    kind.key == "clear" && random.rand(RAINBOW_ODDS).zero? ? find("rainbow") : kind
  end

  def self.slot(at = Time.current) = at.to_i / SLOT.to_i

  def self.find(key) = KINDS.find { |kind| kind.key == key }
end
