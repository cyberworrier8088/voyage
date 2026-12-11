# frozen_string_literal: true

# The species that bite at the fishing islet. Difficulty and motion follow Stardew Valley's
# fishing minigame: difficulty sets how often and how far the fish moves, motion sets its style.
# `rarity` is the species' weight in a roll; `tier` buckets it for bait and the fish log.
# `sprite` is the row in app/assets/images/fish/deep-sea-creatures.png, nil for the drawn silhouette.
class Fish < Data.define(:key, :name, :zone, :motion, :difficulty, :min_grams, :max_grams, :rarity, :color, :sprite)
  TIERS = %w[common uncommon rare legendary].freeze
  ZONES = %w[shallow deep].freeze

  def self.all = SPECIES

  def self.find(key) = SPECIES.find { |fish| fish.key == key }

  def self.in(zone) = SPECIES.select { |fish| fish.zone == zone }

  # tier_weights multiplies each species' rarity by its tier's factor; a missing tier counts as 1.
  def self.roll(zone: "shallow", tier_weights: {}, random: Random)
    pool = self.in(zone).map { |fish| [ fish, fish.rarity * tier_weights.fetch(fish.tier, 1) ] }
    pick = random.rand * pool.sum(&:last)
    pool.find { |_, weight| (pick -= weight).negative? }&.first || pool.last.first
  end

  def tier
    if rarity >= 20 then "common"
    elsif rarity >= 10 then "uncommon"
    elsif rarity >= 3 then "rare"
    else "legendary"
    end
  end

  # A stronger cast shifts the weight toward the heavy end; bias shifts it further either way.
  def roll_grams(power, bias: 0.0, random: Random)
    share = (random.rand**1.6 * 0.7 + power.to_f.clamp(0.0, 1.0) * 0.3 + bias).clamp(0.0, 1.0)
    (min_grams + (max_grams - min_grams) * share).round
  end

  # Stardew takes an inch off the fish for every 800 ms it spends outside the bar; this is that inch.
  def size_step = [ (max_grams - min_grams) / 16, 1 ].max

  def shrink(grams, steps:, perfect:)
    steps = steps.to_i.clamp(0, 1_000)
    steps += 1 if !perfect && grams >= max_grams
    [ grams - steps * size_step, min_grams ].max
  end

  def self.shallow(key, name, motion, difficulty, min_grams, max_grams, rarity, color)
    new(key:, name:, zone: "shallow", motion:, difficulty:, min_grams:, max_grams:, rarity:, color:, sprite: nil)
  end

  def self.deep(sprite, key, name, motion, difficulty, min_grams, max_grams, rarity, color)
    new(key:, name:, zone: "deep", motion:, difficulty:, min_grams:, max_grams:, rarity:, color:, sprite:)
  end

  SPECIES = [
    shallow("sardine", "Sardine", "mixed", 30, 40, 180, 30, "#9fb4c7"),
    shallow("anchovy", "Anchovy", "dart", 30, 15, 60, 25, "#7fa3b5"),
    shallow("herring", "Herring", "dart", 25, 150, 700, 22, "#b7c4cf"),
    shallow("red_snapper", "Red Snapper", "mixed", 40, 500, 5_000, 14, "#d9644f"),
    shallow("sea_cucumber", "Sea Cucumber", "sinker", 40, 100, 900, 12, "#8a6b4f"),
    shallow("halibut", "Halibut", "sinker", 50, 2_000, 40_000, 9, "#a39a7e"),
    shallow("eel", "Eel", "smooth", 70, 400, 3_500, 7, "#5f6f3d"),
    shallow("tuna", "Tuna", "smooth", 70, 8_000, 90_000, 6, "#3f5f8a"),
    shallow("squid", "Squid", "sinker", 75, 300, 2_500, 5, "#e3a6b5"),
    shallow("pufferfish", "Pufferfish", "floater", 80, 200, 1_500, 4, "#e7cd65"),
    shallow("octopus", "Octopus", "sinker", 95, 3_000, 15_000, 2, "#b0527a"),

    deep(22, "lanternfish", "Lanternfish", "dart", 40, 2, 30, 25, "#6a3e6a"),
    deep(14, "northern_shrimp", "Northern Shrimp", "dart", 35, 5, 25, 22, "#e88aa0"),
    deep(20, "giant_tube_worm", "Giant Tube Worm", "sinker", 30, 300, 1_500, 18, "#c8d0d0"),
    deep(28, "sea_pig", "Sea Pig", "sinker", 30, 100, 400, 18, "#e07a9a"),
    deep(2, "hagfish", "Hagfish", "smooth", 55, 40, 400, 16, "#7a6460"),
    deep(15, "sea_spider", "Sea Spider", "sinker", 40, 5, 60, 15, "#e8842a"),
    deep(1, "sea_angel", "Sea Angel", "floater", 45, 1, 10, 14, "#cfe3e6"),
    deep(3, "giant_isopod", "Giant Isopod", "sinker", 45, 500, 1_700, 14, "#a7a9b8"),
    deep(6, "blobfish", "Blobfish", "sinker", 35, 1_000, 2_500, 12, "#c08878"),
    deep(27, "hyperiid_amphipod", "Hyperiid Amphipod", "dart", 50, 1, 3, 12, "#8a4ab0"),
    deep(11, "comb_jelly", "Comb Jelly", "floater", 50, 10, 200, 10, "#5a6fd6"),
    deep(13, "red_frogfish", "Red Frogfish", "mixed", 55, 100, 800, 9, "#f0a030"),
    deep(0, "dumbo_octopus", "Dumbo Octopus", "floater", 60, 500, 5_900, 8, "#f0a040"),
    deep(4, "gulper_eel", "Gulper Eel", "smooth", 70, 100, 1_000, 7, "#5b2a5e"),
    deep(17, "black_swallower", "Black Swallower", "sinker", 60, 50, 200, 7, "#6b5a5a"),
    deep(9, "humpback_anglerfish", "Humpback Anglerfish", "mixed", 70, 50, 500, 6, "#4f7a3c"),
    deep(19, "fangtooth", "Fangtooth", "mixed", 65, 50, 250, 6, "#d9502e"),
    deep(23, "spirula", "Spirula", "floater", 60, 3, 20, 6, "#f0a040"),
    deep(16, "black_dragonfish", "Black Dragonfish", "dart", 75, 15, 80, 5, "#7a3e9a"),
    deep(5, "vampire_squid", "Vampire Squid", "floater", 80, 50, 300, 4, "#e7869a"),
    deep(8, "japanese_spider_crab", "Japanese Spider Crab", "sinker", 75, 15_000, 20_000, 4, "#d9502e"),
    deep(10, "viperfish", "Viperfish", "dart", 80, 50, 200, 4, "#5c5058"),
    deep(21, "yeti_crab", "Yeti Crab", "sinker", 70, 100, 400, 4, "#c8ccd0"),
    deep(30, "whipnose_anglerfish", "Whipnose Anglerfish", "mixed", 75, 50, 300, 4, "#c8d8e0"),
    deep(12, "barreleye", "Barreleye", "mixed", 85, 30, 100, 3, "#3f5a3f"),
    deep(18, "ghost_shark", "Ghost Shark", "smooth", 80, 1_000, 3_000, 3, "#8d93a0"),
    deep(25, "nautilus", "Nautilus", "floater", 75, 400, 1_200, 3, "#e8a070"),
    deep(24, "mantis_shrimp", "Mantis Shrimp", "dart", 90, 20, 150, 2, "#2fae9a"),
    deep(29, "frilled_shark", "Frilled Shark", "smooth", 90, 10_000, 45_000, 2, "#6b5c50"),
    deep(7, "goblin_shark", "Goblin Shark", "dart", 95, 60_000, 210_000, 1, "#3b6fcf"),
    deep(26, "coelacanth", "Coelacanth", "smooth", 95, 40_000, 95_000, 1, "#6f8f4a")
  ].freeze
end
