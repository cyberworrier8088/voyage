# frozen_string_literal: true

# Every user-visible name for the program lives here. Renaming the site is a
# change to this file, not a grep across the views.
module Keep
  NAME = "THE KEEP"
  TAGLINE = "A You Ship, We Ship hall for makers"

  # The front gate is a game's main menu — a wordmark and one button, no sales
  # copy — so the three steps live behind its ? key rather than on the page.
  STEPS = [
    [ "Build", "Make something real and keep Hackatime running while you work." ],
    [ "Submit", "A title, a description, a screenshot, and the projects behind it." ],
    [ "We ship", "A reviewer reads it and the hours. Ship, and we ship back." ]
  ].freeze
end
