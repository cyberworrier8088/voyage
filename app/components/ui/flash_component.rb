# frozen_string_literal: true

module Ui
  # Renders the whole flash hash. Rails uses a handful of key names for the
  # same two ideas; map them here once rather than in the layout.
  class FlashComponent < BaseComponent
    TONES = {
      "notice"  => { classes: "border-verdant-500/50 bg-verdant-700/20 text-verdant-300", icon: "✦" },
      "success" => { classes: "border-verdant-500/50 bg-verdant-700/20 text-verdant-300", icon: "✦" },
      "alert"   => { classes: "border-ember-500/50 bg-ember-700/20 text-ember-300", icon: "⚠" },
      "error"   => { classes: "border-ember-500/50 bg-ember-700/20 text-ember-300", icon: "⚠" }
    }.freeze
    DEFAULT_TONE = { classes: "border-arcane-500/50 bg-arcane-700/20 text-arcane-300", icon: "◆" }.freeze

    def initialize(flash)
      @messages = flash.to_h.select { |_, value| value.present? }
    end

    def render? = @messages.any?

    private

    attr_reader :messages

    def tone_for(key) = TONES.fetch(key.to_s, DEFAULT_TONE)
  end
end
