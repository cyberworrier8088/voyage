# frozen_string_literal: true

module Ui
  # The signpost: the left sidebar, shared by both layouts. `links` is a plain
  # array so the admin layout can pass a different set without a second
  # component.
  #
  # Modelled on hackclub/rpg's Signpost: each destination is a timber plate
  # hanging between two posts, rather than a row of tabs.
  class NavComponent < BaseComponent
    Link = Data.define(:label, :href, :active)

    def initialize(current_user:, links: [], badge: nil)
      @current_user = current_user
      @links = links
      @badge = badge
    end

    private

    attr_reader :current_user, :links, :badge

    # The plate itself. Active reads as lit; the rest sit in shadow until they
    # are the one being considered — under a pointer or under focus, because a
    # sign that only answers a mouse is a signpost half the room cannot read.
    # `key-lift` carries both, and the timing with them.
    def plate_classes(active)
      base = "sign-plate key-lift group flex items-center justify-between gap-2 px-3 py-2.5 " \
             "text-sm uppercase tracking-[0.14em]"

      if active
        "#{base} border-brass-600 bg-timber-600 text-brass-400"
      else
        "#{base} text-parchment-300 hover:bg-timber-600 hover:text-brass-400 " \
          "focus-visible:bg-timber-600 focus-visible:text-brass-400"
      end
    end
  end
end
