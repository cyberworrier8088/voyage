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

  # The mark, for the places that want the sigil on its own rather than the
  # wordmark: the loading curtain between pages, and the browser tab. Same
  # reasoning as the map — art out of public/, named once.
  LOGO_URL = "/logo.png"

  # The front gate is a game's main menu: a wordmark and one control, no sales
  # copy, so the three steps live behind its ? key rather than on the page.
  STEPS = [
    [ "Build", "Make something real and keep Hackatime running while you work." ],
    [ "Submit", "A title, a description, a screenshot, and the projects behind it." ],
    [ "We ship", "A reviewer reads it and the hours. Ship, and we ship back." ]
  ].freeze
end
