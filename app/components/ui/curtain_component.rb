# frozen_string_literal: true

module Ui
  # The wipe between pages, and the loading screen behind it. Rendered on every
  # page from the layout and inert until Turbo starts a visit; with JavaScript
  # off it never becomes visible at all.
  #
  # See curtain_controller.js. This is only the markup it animates.
  class CurtainComponent < BaseComponent
    # What the loading screen says while it waits. Only ever seen on a slow
    # page, which makes it the rarest copy in the app.
    ERRANDS = [
      "Loading…",
      "Counting the hours…",
      "Getting things ready…",
      "Checking the map…",
      "Warming up…",
      "Almost there…",
      "Finishing up…",
      "Just a moment…"
    ].freeze

    private

    def errand = ERRANDS.sample
  end
end
