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

  ARCADE_TARGET_LABELS = { "lights" => "Max taps", "tide" => "Bubbles cleared", "crates" => "Rows cleared",
                           "market" => "Points" }.freeze
  ARCADE_TARGET_UNITS = { "lights" => "tap", "tide" => "bubble", "crates" => "row", "market" => "point" }.freeze

  def arcade_tile(game) = ARCADE_TILES.fetch(game)

  # The game, board size and target of a Fairgrounds campaign step, such as "Tide Pop, 40+ bubbles".
  # Nil for a step that takes any game.
  def arcade_step_detail(step)
    return unless step.arcade_game

    game = arcade_tile(step.arcade_game)[:name]
    game = "#{game} (#{step.arcade_variant})" if step.arcade_variant
    return game unless step.reach_arcade_target?

    units = ARCADE_TARGET_UNITS.fetch(step.arcade_game).pluralize(step.arcade_target)
    count = number_with_delimiter(step.arcade_target)
    lower = Arcade.game(step.arcade_game)[:better] == :lower
    "#{game}, #{lower ? "#{count} #{units} max" : "#{count}+ #{units}"}"
  end

  def arcade_score(game, score)
    [ number_with_delimiter(score), arcade_tile(game)[:unit]&.pluralize(score) ].compact.join(" ")
  end

  def arcade_sigil(game)
    tag.span(class: "sigil arcade__sigil", aria: { hidden: true },
             style: "--sigil: url(#{image_path("landing/#{arcade_tile(game)[:sigil]}.png")})")
  end
end
