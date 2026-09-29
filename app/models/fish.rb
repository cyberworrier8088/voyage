# frozen_string_literal: true

# The species that bite at the fishing islet. Difficulty and motion follow Stardew Valley's
# fishing minigame: difficulty sets how often and how far the fish moves, motion sets its style.
class Fish < Data.define(:key, :name, :motion, :difficulty, :min_grams, :max_grams, :rarity, :color)
  def self.all = SPECIES

  def self.find(key) = SPECIES.find { |fish| fish.key == key }

  def self.roll(random: Random)
    pick = random.rand(SPECIES.sum(&:rarity))
    SPECIES.find { |fish| (pick -= fish.rarity).negative? }
  end

  # A stronger cast shifts the weight toward the heavy end.
  def roll_grams(power, random: Random)
    share = (random.rand**1.6 * 0.7 + power.to_f.clamp(0.0, 1.0) * 0.3).clamp(0.0, 1.0)
    (min_grams + (max_grams - min_grams) * share).round
  end

  # Stardew takes an inch off the fish for every 800 ms it spends outside the bar; this is that inch.
  def size_step = [ (max_grams - min_grams) / 16, 1 ].max

  def shrink(grams, steps:, perfect:)
    steps = steps.to_i.clamp(0, 1_000)
    steps += 1 if !perfect && grams >= max_grams
    [ grams - steps * size_step, min_grams ].max
  end

  SPECIES = [
    new(key: "sardine", name: "Sardine", motion: "mixed", difficulty: 30, min_grams: 40, max_grams: 180, rarity: 30, color: "#9fb4c7"),
    new(key: "anchovy", name: "Anchovy", motion: "dart", difficulty: 30, min_grams: 15, max_grams: 60, rarity: 25, color: "#7fa3b5"),
    new(key: "herring", name: "Herring", motion: "dart", difficulty: 25, min_grams: 150, max_grams: 700, rarity: 22, color: "#b7c4cf"),
    new(key: "red_snapper", name: "Red Snapper", motion: "mixed", difficulty: 40, min_grams: 500, max_grams: 5_000, rarity: 14, color: "#d9644f"),
    new(key: "sea_cucumber", name: "Sea Cucumber", motion: "sinker", difficulty: 40, min_grams: 100, max_grams: 900, rarity: 12, color: "#8a6b4f"),
    new(key: "halibut", name: "Halibut", motion: "sinker", difficulty: 50, min_grams: 2_000, max_grams: 40_000, rarity: 9, color: "#a39a7e"),
    new(key: "eel", name: "Eel", motion: "smooth", difficulty: 70, min_grams: 400, max_grams: 3_500, rarity: 7, color: "#5f6f3d"),
    new(key: "tuna", name: "Tuna", motion: "smooth", difficulty: 70, min_grams: 8_000, max_grams: 90_000, rarity: 6, color: "#3f5f8a"),
    new(key: "squid", name: "Squid", motion: "sinker", difficulty: 75, min_grams: 300, max_grams: 2_500, rarity: 5, color: "#e3a6b5"),
    new(key: "pufferfish", name: "Pufferfish", motion: "floater", difficulty: 80, min_grams: 200, max_grams: 1_500, rarity: 4, color: "#e7cd65"),
    new(key: "octopus", name: "Octopus", motion: "sinker", difficulty: 95, min_grams: 3_000, max_grams: 15_000, rarity: 2, color: "#b0527a")
  ].freeze
end
