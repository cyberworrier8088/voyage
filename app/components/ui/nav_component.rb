# frozen_string_literal: true

module Ui
  # The masthead, shared by both layouts. `links` is a plain array so the
  # admin layout can pass a different set without a second component.
  class NavComponent < BaseComponent
    Link = Data.define(:label, :href, :active)

    def initialize(current_user:, links: [], badge: nil)
      @current_user = current_user
      @links = links
      @badge = badge
    end

    private

    attr_reader :current_user, :links, :badge

    def link_classes(active)
      base = "rounded-md px-3 py-1.5 text-sm transition-colors"
      active ? "#{base} bg-brass-700/25 text-brass-400" : "#{base} text-parchment-300 hover:text-brass-400"
    end
  end
end
