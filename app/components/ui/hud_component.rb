# frozen_string_literal: true

module Ui
  class HudComponent < BaseComponent
    def initialize(title:, subtitle: nil)
      @title = title
      @subtitle = subtitle
    end

    private

    attr_reader :title, :subtitle
  end
end
