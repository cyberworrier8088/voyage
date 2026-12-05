# frozen_string_literal: true

module Ui
  class BackLinkComponent < BaseComponent
    def initialize(href:, label:, **options)
      @href = href
      @label = label
      @options = options
    end

    def call
      link_to(@href, title: @label, **press_data(merge_attrs("back-link", @options))) do
        render(Ui::IconComponent.new(:arrow_left)) + tag.span(@label, class: "back-link__label")
      end
    end
  end
end
