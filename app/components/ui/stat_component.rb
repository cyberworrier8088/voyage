# frozen_string_literal: true

module Ui
  class StatComponent < BaseComponent
    TONES = %i[gold green red sky neutral].freeze

    def initialize(label:, value:, hint: nil, tone: :gold, **options)
      @label = label
      @value = value
      @hint = hint
      @tone = TONES.include?(tone) ? tone : :gold
      @options = options
    end

    def call
      tag.div(**merge_attrs("plate plate--ink stat", @options)) do
        safe_join([
          tag.p(@label, class: "caps-label stat__label"),
          tag.p(@value, class: "tally stat__value stat__value--#{@tone}"),
          (tag.p(@hint, class: "stat__hint") if @hint.present?)
        ].compact)
      end
    end
  end
end
