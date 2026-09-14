# frozen_string_literal: true

module Keep
  NAME = "Voyage"
  TAGLINE = "Build. Battle. Repeat."

  MAP_URL = "/map.svg"
  MAP_WIDTH = 1873
  MAP_HEIGHT = 975

  LOGO_URL = "/logo.webp"

  HERO_WIDTHS = [ 1200, 1800, 2360 ].freeze
  HERO_WIDTH = HERO_WIDTHS.last
  HERO_HEIGHT = 1640

  def self.hero_srcset
    HERO_WIDTHS.map { |w| [ "/hero-#{w}.webp", "#{w}w" ] }
  end

  def self.hero_url = "/hero-#{HERO_WIDTH}.webp"

  RANKS = [
    [ 0, "Stranger" ],
    [ 30, "Squire" ],
    [ 90, "Knight" ],
    [ 200, "Captain" ],
    [ 450, "Champion" ],
    [ 900, "Legend" ]
  ].freeze

  def self.rank_for(coins)
    RANKS.reverse_each { |threshold, name| return name if coins >= threshold }
    RANKS.first.last
  end

  # nil = at the top rank ("nothing further to earn"), distinct from 0 = "0 to go".
  def self.next_rank_for(coins)
    RANKS.find { |threshold, _| coins < threshold }
  end

  Rung = Data.define(:coins) do
    def next_rank = Keep.next_rank_for(coins)

    def floor = RANKS.reverse_each.find { |threshold, _| coins >= threshold }&.first || 0

    def span = next_rank ? next_rank.first - floor : 1

    def progress = next_rank ? coins - floor : 1

    def to_go = next_rank ? next_rank.first - coins : 0
  end

  def self.rung_for(coins) = Rung.new(coins: coins)

  STEPS = [
    [ "Build", "Make something real and keep Hackatime running while you work." ],
    [ "Submit", "A title, a description, a screenshot, and the projects behind it." ],
    [ "We ship", "A reviewer reads it and the hours. Ship, and we ship back." ]
  ].freeze
end
