# frozen_string_literal: true

module Ui
  class BadgeComponent < BaseComponent
    TONES = %i[neutral gold green red grape sky pink].freeze

    def initialize(label = nil, tone: :neutral, icon: nil, **options)
      @label = label
      @tone = TONES.include?(tone) ? tone : :neutral
      @icon = icon
      @options = options
    end

    def call
      tag.span(**merge_attrs(classes, @options)) do
        safe_join([ icon, @label || content ].compact)
      end
    end

    private

    def icon
      return if @icon.blank?
      return render(IconComponent.new(@icon, class: "size-3.5")) if @icon.is_a?(Symbol)

      tag.span(@icon, aria: { hidden: true })
    end

    def classes = [ "chip", ("chip--#{@tone}" unless @tone == :neutral) ]
  end
end
