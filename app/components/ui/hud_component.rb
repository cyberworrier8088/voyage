# frozen_string_literal: true

module Ui
  class HudComponent < BaseComponent
    def initialize(title:, subtitle: nil, back_label: "Home", back_href: nil)
      @title = title
      @subtitle = subtitle
      @back_label = back_label
      @back_href = back_href
    end

    private

    attr_reader :title, :subtitle, :back_label

    def back_href = @back_href || helpers.overview_path
  end
end
