# frozen_string_literal: true

module Ui
  # Renders the whole flash hash. Rails uses a handful of key names for the
  # same two ideas; map them here once rather than in the layout.
  class FlashComponent < BaseComponent
    # A tone is a border, a text colour and a wash. The wash goes through
    # `--toast-tint` rather than a `bg-*` utility: `.toast` paints an opaque
    # base so a notification is readable over the map and the fire, and a
    # utility would overwrite that base instead of tinting it. See `.toast`.
    GREEN  = "border-verdant-500/50 text-verdant-300 [--toast-tint:var(--color-verdant-700)]"
    RED    = "border-ember-500/50 text-ember-300 [--toast-tint:var(--color-ember-700)]"
    PURPLE = "border-arcane-500/50 text-arcane-300 [--toast-tint:var(--color-arcane-700)]"

    TONES = {
      "notice"  => { classes: GREEN, icon: "✦" },
      "success" => { classes: GREEN, icon: "✦" },
      "alert"   => { classes: RED, icon: "⚠" },
      "error"   => { classes: RED, icon: "⚠" }
    }.freeze
    DEFAULT_TONE = { classes: PURPLE, icon: "◆" }.freeze

    def initialize(flash)
      @messages = flash.to_h.select { |_, value| value.present? }
    end

    def render? = @messages.any?

    private

    attr_reader :messages

    def tone_for(key) = TONES.fetch(key.to_s, DEFAULT_TONE)
  end
end
