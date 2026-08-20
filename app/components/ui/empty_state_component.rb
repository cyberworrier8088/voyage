# frozen_string_literal: true

module Ui
  # What a list looks like when it has nothing in it. Worth a component: empty
  # states are where a fantasy theme either lands or reads as an error page.
  class EmptyStateComponent < BaseComponent
    renders_one :action

    def initialize(title:, description: nil, glyph: "✦")
      @title = title
      @description = description
      @glyph = glyph
    end

    private

    attr_reader :title, :description, :glyph
  end
end
