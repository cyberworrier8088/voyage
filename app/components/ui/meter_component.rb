# frozen_string_literal: true

module Ui
  # A quantity, drawn as a run of notches.
  #
  #   render Ui::MeterComponent.new(value: 4, max: 10, tone: :verdant,
  #                                 label: "Might")
  #
  # Notched rather than solid, because "four of ten" is the sentence an ability
  # score is making and a smooth bar says "some of the way" instead. The notch
  # spacing is derived from `max`, so a meter out of 10 has ten divisions and a
  # meter out of 6 has six, and nothing has to be told twice.
  #
  # The fill is on the element as an inline style, so the meter is correct
  # before any JavaScript runs. `meter_controller` only takes it from zero and
  # puts it back, which makes the animation an enhancement in the literal
  # sense: remove the controller and the number is still right.
  class MeterComponent < BaseComponent
    TONES = %i[brass verdant arcane ember].freeze

    # Above this the divisions stop being countable and start being texture, so
    # the meter draws a coarser grid rather than a hundred hairlines.
    MAX_NOTCHES = 20

    # `animate:` takes `true`, `false`, or `:deferred`, meaning armed but not yet
    # connected, for a meter that belongs to a beat later in a sequence. See
    # the `data-arm` convention in docs/game-feel.md.
    def initialize(value:, max:, tone: :verdant, label: nil, animate: true, **options)
      @value = value.to_i
      @max = [ max.to_i, 1 ].max
      @tone = TONES.include?(tone) ? tone : :verdant
      @label = label
      @animate = animate
      @options = options
    end

    def call
      tag.div(**merge_attrs(classes, wrapper_options)) do
        tag.span(nil, class: "meter__fill", data: { meter_target: ("fill" if @animate) }.compact)
      end
    end

    private

    def classes = "meter meter--#{@tone}"

    def wrapper_options
      @options.merge(
        style: [ @options[:style], "--meter-step: #{step}%", "--meter-fill: #{fill}" ].compact.join("; "),
        # A meter is a real ARIA role and a real value: a screen reader should
        # be told "4 of 10", not handed a decorative div. `aria-label` and not
        # a visible-text association, because the label beside it is a heading
        # that already says other things.
        role: "meter",
        aria: {
          valuenow: @value, valuemin: 0, valuemax: @max,
          valuetext: "#{@value} of #{@max}",
          label: @label
        }.compact,
        data: animation_data
      )
    end

    def animation_data
      return @options[:data] unless @animate

      data = (@options[:data] || {}).merge(meter_fill_value: fill.to_s)
      # Deferred means everything is in place except the controller, which
      # whatever owns the sequence attaches when this beat comes round. The
      # server-rendered fill is already correct either way, so a sequence that
      # never gets that far leaves a right meter rather than an empty one.
      data.merge(@animate == :deferred ? { arm: "meter" } : { controller: "meter" })
    end

    # A ratio and not a percentage: the fill is scaled rather than resized, so
    # that a page of meters does not put a layout pass in every frame. See the
    # `.meter__fill` rule.
    def fill = (@value.clamp(0, @max) / @max.to_f).round(4)

    # One notch per unit while that is countable, and a divisor of `max` after
    # that, so the divisions still line up with real values rather than falling
    # between them.
    def step
      notches = @max <= MAX_NOTCHES ? @max : (2..MAX_NOTCHES).reverse_each.find { |n| (@max % n).zero? } || 10
      (100.0 / notches).round(4)
    end
  end
end
