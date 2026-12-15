# frozen_string_literal: true

module ArcadeHelper
  ARCADE_TILES = {
    "lights" => { name: "Harbor Lights", sigil: "voyager", unit: "tap", restart: "New board",
                  lore: "Treasure Island needs light! Turn on the lighthouse in the Hotspot by flipping all the tiles to light. " \
                        "Or, fight for the Dark Side™ and keep them off.",
                  how: "Tap a lantern to flip it and the ones touching it. " \
                       "Make them all lit or all dark in as few taps as you can." },
    "tide" => { name: "Tide Pop", sigil: "mount-blair", unit: nil, restart: "New game",
                lore: "There's an infestation of strange objects washing up over at Quicksand Island... " \
                      "Clear them out so Mister Anchovy can keep on fishing!",
                how: "Aim and shoot bubbles to match three or more of a kind. You lose if bubbles cross the red line." },
    "crates" => { name: "Crate Hold", sigil: "merino-fields", unit: "row", restart: "New game",
                  lore: "Annie's shop has gotten out of control! Help her inventory and sort her tetromino-shaped goods " \
                        "so she can sell them to Voyagers.",
                  how: "Move and rotate the falling crates to fill whole rows, which clear. The game ends when the hold fills up." },
    "market" => { name: "Market Swap", sigil: "ferris-city", unit: nil, restart: "New game",
                  lore: "Uh-oh, you've got a quota to meet. Sell all your wares by matching ones with the same icon " \
                        "at Ferris City's marketplace before the day ends!",
                  how: "Swap two neighbouring tiles to line up three or more of the same icon. " \
                       "Reach the target score before your moves run out." }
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
