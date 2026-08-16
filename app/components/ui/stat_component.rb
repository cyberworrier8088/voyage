# frozen_string_literal: true

module Ui
  # A single number with a label, for the admin dashboard's summary row.
  class StatComponent < BaseComponent
    def initialize(label:, value:, hint: nil, tone: :brass, **options)
      @label = label
      @value = value
      @hint = hint
      @tone = tone
      @options = options
    end

    def call
      tag.div(**merge_attrs("card card-corners px-5 py-4", @options)) do
        safe_join([
          tag.p(@label, class: "caps-label text-parchment-500"),
          # `tally` is tabular figures, so a row of stats keeps its labels in
          # line whatever the numbers are.
          tag.p(@value, class: "tally mt-2 font-display text-3xl leading-none #{value_color}"),
          (tag.p(@hint, class: "mt-1.5 text-xs text-parchment-500") if @hint.present?)
        ].compact)
      end
    end

    private

    def value_color
      { brass: "text-brass-400", verdant: "text-verdant-300",
        ember: "text-ember-300", arcane: "text-arcane-300" }.fetch(@tone, "text-brass-400")
    end
  end
end
