# frozen_string_literal: true

module Ui
  # The shape /inventory, /leaderboard and /settings share: a page header with
  # a link home, and the page's own panels under it.
  #
  #   render Ui::HudComponent.new(title: "Inventory", subtitle: "…") do
  #     "body"
  #   end
  #
  # Each is a page at its own address rather than an overlay: a page has a URL
  # you can send someone, a back button that means what it says, and one
  # rendering rather than two depending on the request headers.
  class HudComponent < BaseComponent
    def initialize(title:, subtitle: nil)
      @title = title
      @subtitle = subtitle
    end

    private

    attr_reader :title, :subtitle
  end
end
