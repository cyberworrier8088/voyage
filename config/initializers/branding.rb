# frozen_string_literal: true

# Every user-visible name for the program. Renaming the site is a change here,
# not a grep across the views.
module Keep
  NAME = "Voyage"
  TAGLINE = "Build. Battle. Repeat."

  # Out of public/ rather than the asset pipeline, like the hero and the
  # wordmark, so it is a root-relative path and carries no digest.
  MAP_URL = "/map.svg"
  # Passed to the `<img>` so the browser reserves the box before 774 KB of
  # path data parses.
  MAP_WIDTH = 1873
  MAP_HEIGHT = 975

  LOGO_URL = "/logo.webp"

  # WebP with no JPEG fallback on purpose: `allow_browser versions: :modern`
  # is defined by Rails as the browsers that support WebP, so anything that
  # could not decode these was already turned away with a 406.
  HERO_WIDTHS = [ 1200, 1800, 2360 ].freeze
  # The CSS overrides both, but the browser needs the ratio to reserve the box.
  HERO_WIDTH = HERO_WIDTHS.last
  HERO_HEIGHT = 1640

  # `[src, descriptor]` pairs for `image_tag`'s `srcset:`. `sizes="100vw"` is
  # accurate, because the hero really is the full width of the window.
  def self.hero_srcset
    HERO_WIDTHS.map { |w| [ "/hero-#{w}.webp", "#{w}w" ] }
  end

  def self.hero_url = "/hero-#{HERO_WIDTH}.webp"

  # Six common words in an order nobody has to be told. Many participants read
  # English as a second language, and a rank whose position you cannot guess
  # carries no information, which is the only thing a rank is for.
  #
  # Thresholds are deliberately uneven: the first three are close together so
  # onboarding has three real moments, and the last two take a season.
  RANKS = [
    [ 0, "Stranger" ],
    [ 30, "Squire" ],
    [ 90, "Knight" ],
    [ 200, "Captain" ],
    [ 450, "Champion" ],
    [ 900, "Legend" ]
  ].freeze

  # Derived from the ledger every time, never a stored column, so there is no
  # second copy to fall out of step.
  def self.rank_for(coins)
    RANKS.reverse_each { |threshold, name| return name if coins >= threshold }
    RANKS.first.last
  end

  # Nil at the top is a real state to draw: "nothing further to earn" is not
  # the same as zero to go.
  def self.next_rank_for(coins)
    RANKS.find { |threshold, _| coins < threshold }
  end

  # Behind the front gate's ? key: the gate itself is a main menu, not a
  # landing page.
  STEPS = [
    [ "Build", "Make something real and keep Hackatime running while you work." ],
    [ "Submit", "A title, a description, a screenshot, and the projects behind it." ],
    [ "We ship", "A reviewer reads it and the hours. Ship, and we ship back." ]
  ].freeze
end
