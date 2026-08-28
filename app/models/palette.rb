# frozen_string_literal: true

# Design tokens read out of the stylesheet, for ImageMagick (the share card)
# which needs `#e1c0a9`, not a CSS custom property. Views don't need this —
# they use `text-brass-400` and let Tailwind resolve it.
#
# Reads application.css instead of restating hexes here, so the palette
# can't drift out of sync with the page.
module Palette
  SOURCE = Rails.root.join("app/assets/tailwind/application.css")

  # `--color-night-900: #14171e;` -> { "night-900" => "#14171e" }.
  TOKEN = /--color-([a-z0-9-]+):\s*(#[0-9a-fA-F]{3,8})/

  # Errors rather than defaulting: a renamed token should stop the card
  # being drawn, not draw it in the wrong color.
  def self.[](token)
    table.fetch(token) { raise KeyError, "no --color-#{token} in #{SOURCE}" }
  end

  # Parsed once per process; editing the stylesheet needs a server restart.
  def self.table
    @table ||= SOURCE.read.scan(TOKEN).to_h.freeze
  end
end
