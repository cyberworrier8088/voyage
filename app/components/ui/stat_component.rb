# frozen_string_literal: true

module Ui
  class StatComponent < BaseComponent
    TONES = %i[gold green red sky neutral].freeze

    # `about` explains how the figure is calculated; the card shows it on hover or keyboard focus.
    def initialize(label:, value:, hint: nil, tone: :gold, about: nil, **options)
      @label = label
      @value = value
      @hint = hint
      @tone = TONES.include?(tone) ? tone : :gold
      @about = about
      @options = options
    end

    def call
      tag.div(**root_attrs) do
        safe_join([
          tag.p(@label, class: "caps-label stat__label"),
          tag.p(@value, class: "tally stat__value stat__value--#{@tone}"),
          (tag.p(@hint, class: "stat__hint") if @hint.present?),
          (tag.span(@about, role: "tooltip", id: about_id, class: "hint__bubble") if @about)
        ].compact)
      end
    end

    private

    def about_id = "stat-about-#{@label.parameterize}"

    def root_attrs
      attrs = merge_attrs([ "plate plate--ink stat", ("hint stat--about" if @about) ], @options)
      return attrs unless @about

      attrs.merge(tabindex: 0, aria: { describedby: about_id })
    end
  end
end
