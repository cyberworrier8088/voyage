# frozen_string_literal: true

module Ui
  # Small status pill. Used for verification status, admin flags, lock state,
  # Hackatime hours and anything else that is one word of metadata.
  class BadgeComponent < BaseComponent
    TONES = {
      neutral: "bg-night-700/70 text-parchment-300 border-night-400/50",
      brass:   "bg-brass-700/25 text-brass-400 border-brass-600/50",
      verdant: "bg-verdant-700/25 text-verdant-300 border-verdant-500/45",
      ember:   "bg-ember-700/25 text-ember-300 border-ember-500/45",
      arcane:  "bg-arcane-700/30 text-arcane-300 border-arcane-500/45"
    }.freeze

    def initialize(label = nil, tone: :neutral, icon: nil, **options)
      @label = label
      @tone = TONES.key?(tone) ? tone : :neutral
      @icon = icon
      @options = options
    end

    def call
      tag.span(**merge_attrs(classes, @options)) do
        safe_join([ (tag.span(@icon, aria: { hidden: true }) if @icon.present?), @label || content ].compact)
      end
    end

    private

    def classes
      [
        # Square and hard-shadowed, not a pill. One rounded thing left in a set
        # of chamfered plates is what makes the whole set look accidental.
        # `chip` owns the border width, and a `border` utility here would beat it,
        # since utilities outrank the components layer by design.
        "chip inline-flex items-center gap-1.5 px-2.5 py-0.5",
        "text-xs font-medium tracking-wide whitespace-nowrap",
        TONES[@tone]
      ]
    end
  end
end
