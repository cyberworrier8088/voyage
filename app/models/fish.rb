# frozen_string_literal: true

# The species that bite at the fishing islet. Difficulty and motion follow Stardew Valley's
# fishing minigame: difficulty sets how often and how far the fish moves, motion sets its style.
# `rarity` is the species' weight in a roll; `tier` buckets it for bait and the fish log.
# `sprite` is the row in app/assets/images/fish/deep-sea-creatures.png, nil for the drawn silhouette.
class Fish < Data.define(:key, :name, :zone, :motion, :difficulty, :min_grams, :max_grams, :rarity, :color, :sprite, :entry)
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

  def self.shallow(key, name, motion, difficulty, min_grams, max_grams, rarity, color, entry)
    new(key:, name:, zone: "shallow", motion:, difficulty:, min_grams:, max_grams:, rarity:, color:, sprite: nil, entry:)
  end

  def self.deep(sprite, key, name, motion, difficulty, min_grams, max_grams, rarity, color, entry)
    new(key:, name:, zone: "deep", motion:, difficulty:, min_grams:, max_grams:, rarity:, color:, sprite:, entry:)
  end

  SPECIES = [
    shallow("sardine", "Sardine", "mixed", 30, 40, 180, 30, "#9fb4c7",
            "Sardines swim in big schools to make it harder for predators to pick one out."),
    shallow("anchovy", "Anchovy", "dart", 30, 15, 60, 25, "#7fa3b5",
            "Most anchovies get cured in salt before people eat them."),
    shallow("herring", "Herring", "dart", 25, 150, 700, 22, "#b7c4cf",
            "Herring have a gas-filled bladder linked to their ears, so they hear well."),
    shallow("red_snapper", "Red Snapper", "mixed", 40, 500, 5_000, 14, "#d9644f",
            "Red snappers can live for more than 50 years."),
    shallow("sea_cucumber", "Sea Cucumber", "sinker", 40, 100, 900, 12, "#8a6b4f",
            "Sea cucumbers are animals related to starfish and sea urchins."),
    shallow("halibut", "Halibut", "sinker", 50, 2_000, 40_000, 9, "#a39a7e",
            "A halibut is born with an eye on each side, then one eye moves over."),
    shallow("eel", "Eel", "smooth", 70, 400, 3_500, 7, "#5f6f3d",
            "European eels travel to the Sargasso Sea to breed."),
    shallow("tuna", "Tuna", "smooth", 70, 8_000, 90_000, 6, "#3f5f8a",
            "Tuna keep swimming so water keeps flowing over their gills."),
    shallow("squid", "Squid", "sinker", 75, 300, 2_500, 5, "#e3a6b5", "Squid have three hearts."),
    shallow("pufferfish", "Pufferfish", "floater", 80, 200, 1_500, 4, "#e7cd65",
            "Pufferfish swallow water to inflate their bodies when they're threatened."),
    shallow("octopus", "Octopus", "sinker", 95, 3_000, 15_000, 2, "#b0527a", "Octopuses have blue blood."),

    deep(22, "lanternfish", "Lanternfish", "dart", 40, 2, 30, 25, "#6a3e6a",
         "It's among the most numerous fish and rises toward the surface each night to feed."),
    deep(14, "northern_shrimp", "Northern Shrimp", "dart", 35, 5, 25, 22, "#e88aa0",
         "Most start life as males and later turn into females."),
    deep(20, "giant_tube_worm", "Giant Tube Worm", "sinker", 30, 300, 1_500, 18, "#c8d0d0",
         "It has no mouth or gut, and bacteria inside it make its food."),
    deep(28, "sea_pig", "Sea Pig", "sinker", 30, 100, 400, 18, "#e07a9a",
         "It walks on tube feet along the seafloor and eats organic bits from the mud."),
    deep(2, "hagfish", "Hagfish", "smooth", 55, 40, 400, 16, "#7a6460",
         "It ties itself in knots and turns the water around it into slime when it's grabbed."),
    deep(15, "sea_spider", "Sea Spider", "sinker", 40, 5, 60, 15, "#e8842a",
         "It has so little body that some of its organs extend into its legs."),
    deep(1, "sea_angel", "Sea Angel", "floater", 45, 1, 10, 14, "#cfe3e6",
         "It's a swimming sea slug that flaps wing-like feet to get around."),
    deep(3, "giant_isopod", "Giant Isopod", "sinker", 45, 500, 1_700, 14, "#a7a9b8",
         "One in an aquarium once went over four years without eating."),
    deep(6, "blobfish", "Blobfish", "sinker", 35, 1_000, 2_500, 12, "#c08878",
         "It only looks saggy after it's pulled up, because the pressure change warps it."),
    deep(27, "hyperiid_amphipod", "Hyperiid Amphipod", "dart", 50, 1, 3, 12, "#8a4ab0",
         "Many live on jellyfish and use them as a ride and a food source."),
    deep(11, "comb_jelly", "Comb Jelly", "floater", 50, 10, 200, 10, "#5a6fd6",
         "Rows of beating hairs on its body split light into a rainbow shimmer."),
    deep(13, "red_frogfish", "Red Frogfish", "mixed", 55, 100, 800, 9, "#f0a030",
         "It lures prey with a rod on its head, then gulps it down in milliseconds."),
    deep(0, "dumbo_octopus", "Dumbo Octopus", "floater", 60, 500, 5_900, 8, "#f0a040",
         "It swims by flapping ear-like fins and has been filmed deeper than 7,000 meters."),
    deep(4, "gulper_eel", "Gulper Eel", "smooth", 70, 100, 1_000, 7, "#5b2a5e",
         "Its loose jaw opens huge, and its tail tip has a small glowing organ."),
    deep(17, "black_swallower", "Black Swallower", "sinker", 60, 50, 200, 7, "#6b5a5a",
         "It can swallow fish up to twice its length by stretching its stomach."),
    deep(9, "humpback_anglerfish", "Humpback Anglerfish", "mixed", 70, 50, 500, 6, "#4f7a3c",
         "Females have a glowing lure, and the tiny males fuse onto them."),
    deep(19, "fangtooth", "Fangtooth", "mixed", 65, 50, 250, 6, "#d9502e",
         "Its fangs are so long it has pockets in its mouth roof to fit them."),
    deep(23, "spirula", "Spirula", "floater", 60, 3, 20, 6, "#f0a040",
         "It has a coiled shell inside its body and a glowing tip at its rear end."),
    deep(16, "black_dragonfish", "Black Dragonfish", "dart", 75, 15, 80, 5, "#7a3e9a",
         "Males are tiny and have no working gut, while females are far bigger."),
    deep(5, "vampire_squid", "Vampire Squid", "floater", 80, 50, 300, 4, "#e7869a",
         "It's neither a true squid nor an octopus, and it has an order all to itself."),
    deep(8, "japanese_spider_crab", "Japanese Spider Crab", "sinker", 75, 15_000, 20_000, 4, "#d9502e",
         "It has the longest leg span of any arthropod, up to about 3.7 meters."),
    deep(10, "viperfish", "Viperfish", "dart", 80, 50, 200, 4, "#5c5058",
         "Its fangs are so long they can't fit inside its closed mouth."),
    deep(21, "yeti_crab", "Yeti Crab", "sinker", 70, 100, 400, 4, "#c8ccd0",
         "Its hairy claws hold bacteria that it farms and eats."),
    deep(30, "whipnose_anglerfish", "Whipnose Anglerfish", "mixed", 75, 50, 300, 4, "#c8d8e0",
         "Its lure is a long thin filament that can be longer than its whole body."),
    deep(12, "barreleye", "Barreleye", "mixed", 85, 30, 100, 3, "#3f5a3f",
         "Its head is transparent, and its tube-shaped eyes rotate to look up or forward."),
    deep(18, "ghost_shark", "Ghost Shark", "smooth", 80, 1_000, 3_000, 3, "#8d93a0",
         "It's a chimaera, a group that split from true sharks about 400 million years ago."),
    deep(25, "nautilus", "Nautilus", "floater", 75, 400, 1_200, 3, "#e8a070",
         "It adjusts its buoyancy using gas and fluid in its shell chambers."),
    deep(24, "mantis_shrimp", "Mantis Shrimp", "dart", 90, 20, 150, 2, "#2fae9a",
         "It punches so fast that the water behind its club forms bursting bubbles."),
    deep(29, "frilled_shark", "Frilled Shark", "smooth", 90, 10_000, 45_000, 2, "#6b5c50",
         "It has about 300 tiny three-pronged teeth in 25 rows."),
    deep(7, "goblin_shark", "Goblin Shark", "dart", 95, 60_000, 210_000, 1, "#3b6fcf",
         "Its jaws can shoot forward to grab prey."),
    deep(26, "coelacanth", "Coelacanth", "smooth", 95, 40_000, 95_000, 1, "#6f8f4a",
         "It was thought extinct until a fisherman caught one off South Africa in 1938.")
  ].freeze
end
