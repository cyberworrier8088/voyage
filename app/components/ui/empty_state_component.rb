# frozen_string_literal: true

module Ui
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
