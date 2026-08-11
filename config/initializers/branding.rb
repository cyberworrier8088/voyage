# frozen_string_literal: true

# Every user-visible name for the program lives here. Renaming the site is a
# change to this file, not a grep across the views.
module Keep
  NAME = "THE KEEP"
  TAGLINE = "A You Ship, We Ship hall for makers"

  # The map under the lord's letter on the front gate. Vellum on ink, sized to
  # the aspect the section crops to. Replace with a real asset when there is
  # one — this is the only reference to it.
  MAP_PLACEHOLDER_URL =
    "https://placehold.co/1600x1100/d9c6a2/2a1d14/png?text=Map+of+the+Marchlands"

  # The front gate is a game's main menu — a wordmark and one button, no sales
  # copy — so the three steps live behind its ? key rather than on the page.
  STEPS = [
    [ "Build", "Make something real and keep Hackatime running while you work." ],
    [ "Submit", "A title, a description, a screenshot, and the projects behind it." ],
    [ "We ship", "A reviewer reads it and the hours. Ship, and we ship back." ]
  ].freeze
end
