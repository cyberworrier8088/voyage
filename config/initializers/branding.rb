# frozen_string_literal: true

# Every user-visible name for the program. Renaming the site is a change here,
# not a grep across the views.
module Keep
  NAME = "Voyage"
  TAGLINE = "Build. Battle. Repeat."

  # Served from public/, not the asset pipeline, so no fingerprint digest.
  MAP_URL = "/map.svg"
  # Reserves the img box before the 774 KB SVG parses.
  MAP_WIDTH = 1873
  MAP_HEIGHT = 975

  LOGO_URL = "/logo.webp"

  # WebP only, no JPEG fallback: `allow_browser versions: :modern` already
  # 406s any browser that can't decode WebP.
  HERO_WIDTHS = [ 1200, 1800, 2360 ].freeze
  HERO_WIDTH = HERO_WIDTHS.last
  HERO_HEIGHT = 1640

  # `[src, descriptor]` pairs for `image_tag`'s `srcset:`.
  def self.hero_srcset
    HERO_WIDTHS.map { |w| [ "/hero-#{w}.webp", "#{w}w" ] }
  end

  def self.hero_url = "/hero-#{HERO_WIDTH}.webp"

  # Thresholds are uneven on purpose: first three are close together for early
  # onboarding moments, last two take much longer.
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

  # nil = at the top rank ("nothing further to earn", distinct from "0 to go").
  def self.next_rank_for(coins)
    RANKS.find { |threshold, _| coins < threshold }
  end

  # Progress within the current rank (not the whole program). Shared by the
  # coins page and outcome cards so their bars always agree.
  Rung = Data.define(:coins) do
    def next_rank = Keep.next_rank_for(coins)

    def floor = RANKS.reverse_each.find { |threshold, _| coins >= threshold }&.first || 0

    def span = next_rank ? next_rank.first - floor : 1

    def progress = next_rank ? coins - floor : 1

    def to_go = next_rank ? next_rank.first - coins : 0
  end

  def self.rung_for(coins) = Rung.new(coins: coins)

  # Shown behind the front gate's ? key.
  STEPS = [
    [ "Build", "Make something real and keep Hackatime running while you work." ],
    [ "Submit", "A title, a description, a screenshot, and the projects behind it." ],
    [ "We ship", "A reviewer reads it and the hours. Ship, and we ship back." ]
  ].freeze
end
