# frozen_string_literal: true

# The design tokens, read out of the stylesheet that defines them.
#
# Views never need this: they use `text-brass-400` and Tailwind resolves it.
# The share card does, because it is drawn by ImageMagick, which has never
# heard of a CSS custom property and wants `#e1c0a9` on its command line.
#
# Reading `application.css` rather than restating the hexes here is the whole
# point. A second copy of the palette would drift the first time somebody
# darkened a ramp, and it would drift silently, because nothing renders the
# card and the page side by side.
module Palette
  SOURCE = Rails.root.join("app/assets/tailwind/application.css")

  # `--color-night-900: #14171e;` -> { "night-900" => "#14171e" }.
  TOKEN = /--color-([a-z0-9-]+):\s*(#[0-9a-fA-F]{3,8})/

  # Missing is an error rather than a default. A renamed token should stop the
  # card being drawn at all, not draw it in whatever colour black happens to be
  # next to.
  def self.[](token)
    table.fetch(token) { raise KeyError, "no --color-#{token} in #{SOURCE}" }
  end

  # Parsed once per process. Editing the stylesheet while the server is up
  # therefore wants a restart, which is the same deal as any other initializer
  # and cheaper than re-reading the file on every card.
  def self.table
    @table ||= SOURCE.read.scan(TOKEN).to_h.freeze
  end
end
