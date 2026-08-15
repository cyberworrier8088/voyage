# frozen_string_literal: true

# Every user-visible name for the program lives here. Renaming the site is a
# change to this file, not a grep across the views.
module Keep
  NAME = "Voyage"
  # Set under the wordmark on the front gate, and reused as the page title's
  # second half, the meta description and the footer line, so the motto only
  # ever exists in one place.
  TAGLINE = "Build. Battle. Repeat."

  # The map under the lord's letter on the front gate. Out of public/ rather
  # than the asset pipeline, like the hero and the wordmark, so it is a
  # root-relative path and carries no digest. Wider than the screen it lands in,
  # and `.marchlands__map` crops it to fit; this is the only reference to it.
  MAP_URL = "/map.svg"
  # The file's own width and height, passed to both `<img>`s so the browser can
  # reserve the box before the SVG parses. It is 774 KB of path data — the
  # export wrote coordinates to as many as fourteen decimal places, and cutting
  # that to one or two took 180 KB off without moving a pixel — so it is well
  # worth not reflowing the page around.
  MAP_WIDTH = 1873
  MAP_HEIGHT = 975

  # The mark, for the places that want the sigil on its own rather than the
  # wordmark: the loading curtain between pages, and the browser tab. Same
  # reasoning as the map — art out of public/, named once.
  LOGO_URL = "/logo.webp"

  # The hero painting behind the fire, at three widths for a `srcset`. WebP with
  # no JPEG fallback on purpose: `allow_browser versions: :modern` in
  # ApplicationController is *defined* by Rails as the browsers that support
  # WebP, so anything that could not decode these has already been turned away
  # at the door with a 406. The original 2360px JPEG was 3.2 MB; the whole set
  # is under 270 KB and only one of them is ever fetched.
  HERO_WIDTHS = [ 1200, 1800, 2360 ].freeze
  # The painting's own pixels, and the `width`/`height` the `<img>` carries so
  # the box is reserved before the bytes land. The CSS overrides both — it is
  # `cover` over the viewport — but the ratio is what the browser needs.
  HERO_WIDTH = HERO_WIDTHS.last
  HERO_HEIGHT = 1640

  # `[src, descriptor]` pairs for `image_tag`'s `srcset:`. Only one of the three
  # is ever fetched; `sizes="100vw"` is what tells the browser which, and it is
  # accurate because the hero really is the full width of the window.
  def self.hero_srcset
    HERO_WIDTHS.map { |w| [ "/hero-#{w}.webp", "#{w}w" ] }
  end

  # The largest candidate, for browsers that ignore `srcset` and for the `src`
  # every `<img>` still has to carry.
  def self.hero_url = "/hero-#{HERO_WIDTH}.webp"

  # What a participant is called as they go, and the coins that get them there.
  #
  # Six common words in an order nobody has to be told. That is the whole
  # requirement and it is a hard one: many participants read English as a
  # second or third language, and a rank whose *position* you cannot guess
  # carries no information at all — which makes an obscure rank name a worse
  # failure here than anywhere else in the app, because the order is the only
  # thing a rank is for.
  #
  # An earlier draft ran Stranger, Retainer, Armiger, Marcher, Warden, Marshal.
  # Every one of the middle four fails that test. These do not.
  #
  # Thresholds are in coins and are deliberately not evenly spaced: the first
  # three are close together so the way in has three real moments in it, and
  # the last two are far apart because they are meant to take a season.
  RANKS = [
    [ 0, "Stranger" ],
    [ 30, "Squire" ],
    [ 90, "Knight" ],
    [ 200, "Captain" ],
    [ 450, "Champion" ],
    [ 900, "Legend" ]
  ].freeze

  # The highest rank whose threshold has been met. Never an index into RANKS
  # from a stored column: the rank is derived from the ledger every time, so
  # there is no second copy of it to fall out of step.
  def self.rank_for(coins)
    RANKS.reverse_each { |threshold, name| return name if coins >= threshold }
    RANKS.first.last
  end

  # The next rung and what it costs, or nil at the top. Nil is a real state the
  # UI has to draw — "nothing further to earn" is not the same as zero to go,
  # and a progress bar sitting at 100% forever says the wrong thing.
  def self.next_rank_for(coins)
    RANKS.find { |threshold, _| coins < threshold }
  end

  # The front gate is a game's main menu: a wordmark and one control, no sales
  # copy, so the three steps live behind its ? key rather than on the page.
  STEPS = [
    [ "Build", "Make something real and keep Hackatime running while you work." ],
    [ "Submit", "A title, a description, a screenshot, and the projects behind it." ],
    [ "We ship", "A reviewer reads it and the hours. Ship, and we ship back." ]
  ].freeze
end
