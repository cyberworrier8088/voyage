# frozen_string_literal: true

module Ui
  # The wipe between pages, and the loading screen behind it. Rendered on every
  # page from the layout and inert until Turbo starts a visit; with JavaScript
  # off it never becomes visible at all.
  #
  # See curtain_controller.js — this is only the markup it animates.
  class CurtainComponent < BaseComponent
    # What the loading screen says while it waits. Only ever seen on a slow
    # page, which makes it the rarest copy in the app.
    ERRANDS = [
      "Fording the marsh…",
      "Saddling the horses…",
      "Counting the hours…",
      "Consulting the map…",
      "Waking the gatekeeper…",
      "Feeding the fire…",
      "Sharpening the quills…",
      "Walking the long road…"
    ].freeze

    private

    def errand = ERRANDS.sample
  end
end
