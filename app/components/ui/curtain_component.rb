# frozen_string_literal: true

module Ui
  # Page transition wipe + loading screen. Rendered on every page from the
  # layout; inert until Turbo starts a visit, never visible without JS.
  # Animated by curtain_controller.js.
  class CurtainComponent < BaseComponent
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
