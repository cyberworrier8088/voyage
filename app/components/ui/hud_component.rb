# frozen_string_literal: true

module Ui
  # Shared page header (link home + title/subtitle) used by /inventory,
  # /leaderboard and /settings.
  #
  #   render Ui::HudComponent.new(title: "Inventory", subtitle: "…") do
  #     "body"
  #   end
  class HudComponent < BaseComponent
    def initialize(title:, subtitle: nil)
      @title = title
      @subtitle = subtitle
    end

    private

    attr_reader :title, :subtitle
  end
end
