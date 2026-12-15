# frozen_string_literal: true

module ArcadeHelper
  ARCADE_TILES = {
    "lights" => { name: "Harbor Lights", sigil: "voyager", unit: "tap", restart: "New board" },
    "tide" => { name: "Tide Pop", sigil: "mount-blair", unit: nil, restart: "New game" },
    "crates" => { name: "Crate Hold", sigil: "merino-fields", unit: "row", restart: "New game" },
    "market" => { name: "Market Swap", sigil: "ferris-city", unit: nil, restart: "New game" }
  }.freeze

  def arcade_tile(game) = ARCADE_TILES.fetch(game)

  def arcade_score(game, score)
    [ number_with_delimiter(score), arcade_tile(game)[:unit]&.pluralize(score) ].compact.join(" ")
  end

  def arcade_sigil(game)
    tag.span(class: "sigil arcade__sigil", aria: { hidden: true },
             style: "--sigil: url(#{image_path("landing/#{arcade_tile(game)[:sigil]}.png")})")
  end
end
