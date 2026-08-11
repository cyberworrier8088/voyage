# frozen_string_literal: true

module Ui
  # What a list looks like when it has nothing in it. Worth a component: empty
  # states are where a fantasy theme either lands or reads as an error page.
  class EmptyStateComponent < BaseComponent
    renders_one :action

    def initialize(title:, description: nil, glyph: "✦", **options)
      @title = title
      @description = description
      @glyph = glyph
      @options = options
    end

    private

    attr_reader :title, :description, :glyph

    def wrapper_attrs
      merge_attrs("flex flex-col items-center justify-center px-6 py-14 text-center", @options)
    end
  end
end
