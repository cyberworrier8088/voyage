# frozen_string_literal: true

# Everyone on the map sees the same weather: it is picked from the time slot, not per visit.
module MapWeather
  # The dark theme shows the night label and emoji; the weather itself is the same for everyone.
  Kind = Data.define(:key, :label, :emoji, :weight, :night_label, :night_emoji) do
    def initialize(night_label: nil, night_emoji: nil, **attrs)
      super(night_label: night_label || attrs[:label], night_emoji: night_emoji || attrs[:emoji], **attrs)
    end

    def payload = to_h.except(:weight)
  end

  KINDS = [
    Kind.new(key: "clear", label: "Clear skies", emoji: "☀️", weight: 4, night_label: "Starry night", night_emoji: "🌙"),
    Kind.new(key: "rainbow", label: "Rainbow", emoji: "🌈", weight: 0, night_label: "Shooting star", night_emoji: "🌠"),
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
