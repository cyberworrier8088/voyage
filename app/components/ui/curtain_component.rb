# frozen_string_literal: true

module Ui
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
