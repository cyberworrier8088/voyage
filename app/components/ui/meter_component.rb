# frozen_string_literal: true

module Ui
  # A quantity, drawn as a run of notches.
  #
  #   render Ui::MeterComponent.new(value: 4, max: 10, tone: :verdant, label: "Might")
  #
  # Notched rather than solid, because "four of ten" is the sentence being made
  # and a smooth bar says "some of the way" instead. Notch spacing is derived
  # from `max`, so nothing has to be told twice.
  #
  # The fill is an inline style, so the meter is drawn at its real value in the
  # first paint rather than filling from zero on arrival.
  class MeterComponent < BaseComponent
    TONES = %i[brass verdant arcane ember].freeze

    # Above this the divisions stop being countable and start being texture.
    MAX_NOTCHES = 20

    def initialize(value:, max:, tone: :verdant, label: nil, **options)
      @value = value.to_i
      @max = [ max.to_i, 1 ].max
      @tone = TONES.include?(tone) ? tone : :verdant
      @label = label
      @options = options
    end

    def call
      tag.div(**merge_attrs(classes, wrapper_options)) do
        tag.span(nil, class: "meter__fill")
      end
    end

    private

    def classes = "meter meter--#{@tone}"

    def wrapper_options
      @options.merge(
        style: [ @options[:style], "--meter-step: #{step}%", "--meter-fill: #{fill}" ].compact.join("; "),
        # `aria-label` and not a visible-text association, because the label
        # beside it is a heading that already says other things.
        role: "meter",
        aria: {
          valuenow: @value, valuemin: 0, valuemax: @max,
          valuetext: "#{@value} of #{@max}",
          label: @label
        }.compact
      )
    end

    # A ratio and not a percentage: the fill is scaled rather than resized.
    def fill = (@value.clamp(0, @max) / @max.to_f).round(4)

    # A divisor of `max` past the countable limit, so divisions still line up
    # with real values rather than falling between them.
    def step
      notches = @max <= MAX_NOTCHES ? @max : (2..MAX_NOTCHES).reverse_each.find { |n| (@max % n).zero? } || 10
      (100.0 / notches).round(4)
    end
  end
end
