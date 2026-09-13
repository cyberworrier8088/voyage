# frozen_string_literal: true

module Ui
  class MeterComponent < BaseComponent
    TONES = %i[gold green sky red grape].freeze
    MAX_NOTCHES = 20

    def initialize(value:, max:, tone: :green, label: nil, **options)
      @value = value.to_i
      @max = [ max.to_i, 1 ].max
      @tone = TONES.include?(tone) ? tone : :green
      @label = label
      @options = options
    end

    def call
      tag.div(**merge_attrs("meter meter--#{@tone}", wrapper_options)) do
        tag.span(nil, class: "meter__fill")
      end
    end

    private

    def wrapper_options
      @options.merge(
        style: [ @options[:style], "--meter-step: #{step}%", "--meter-fill: #{fill}" ].compact.join("; "),
        role: "meter",
        aria: {
          valuenow: @value, valuemin: 0, valuemax: @max,
          valuetext: "#{@value} of #{@max}",
          label: @label
        }.compact
      )
    end

    def fill = (@value.clamp(0, @max) / @max.to_f).round(4)

    def step
      notches = @max <= MAX_NOTCHES ? @max : (2..MAX_NOTCHES).reverse_each.find { |n| (@max % n).zero? } || 10
      (100.0 / notches).round(4)
    end
  end
end
