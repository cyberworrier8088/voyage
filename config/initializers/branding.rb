# frozen_string_literal: true

module Keep
  NAME = "Voyage"
  TAGLINE = "Build projects. Earn prizes."

  LOGO_URL = "/logo.webp"
  SMALL_LOGO_URL = "/logo-480.webp"
  ICON_URL = "/icon.png"

  HERO_WIDTHS = [ 1200, 1800, 2360 ].freeze
  HERO_WIDTH = HERO_WIDTHS.last
  HERO_HEIGHT = 1640

  def self.hero_srcset
    HERO_WIDTHS.map { |w| [ "/hero-#{w}.webp", "#{w}w" ] }
  end

  def self.hero_url = "/hero-#{HERO_WIDTH}.webp"

  OG_IMAGE_URL = "/og.jpg"
  OG_WIDTH = 1200
  OG_HEIGHT = 630

  # Coins needed to reach each level, index 0 = level 1. Roughly ×1.7 per step;
  # the top is about 100 hours at ShopItem::COINS_PER_HOUR.
  LEVEL_THRESHOLDS = [ 0, 10, 17, 28, 48, 80, 135, 230, 385, 650 ].freeze
  MAX_LEVEL = LEVEL_THRESHOLDS.size

  def self.level_for(coins)
    LEVEL_THRESHOLDS.rindex { |threshold| coins >= threshold }.to_i + 1
  end

  # nil = at the top level ("nothing further to earn"), distinct from 0 = "0 to go".
  def self.next_level_for(coins)
    index = LEVEL_THRESHOLDS.index { |threshold| coins < threshold }
    index && [ LEVEL_THRESHOLDS[index], index + 1 ]
  end

  Rung = Data.define(:coins) do
    def level = Keep.level_for(coins)

    def next_level = Keep.next_level_for(coins)

    def floor = LEVEL_THRESHOLDS[level - 1]

    def span = next_level ? next_level.first - floor : 1

    def progress = next_level ? coins - floor : 1

    def to_go = next_level ? next_level.first - coins : 0
  end

  def self.rung_for(coins) = Rung.new(coins: coins)
end
