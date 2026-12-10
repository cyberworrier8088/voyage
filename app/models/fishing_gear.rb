# frozen_string_literal: true

# Rods and bait for the fishing islet. Members unlock them by catching fish, never by paying, so
# catches stay worth nothing outside the game. `counts` is a member's catches per species key.
module FishingGear
  Rod = Data.define(:key, :name, :zone, :difficulty, :bite, :bias, :effect, :unlock, :rule) do
    def unlocked?(counts) = rule.call(counts)
  end

  Bait = Data.define(:key, :name, :tier_weights, :bite, :effect, :unlock, :rule) do
    def unlocked?(counts) = rule.call(counts)
  end

  ALWAYS = ->(_) { true }

  def self.species(counts, zone: nil)
    counts.count { |key, count| count.positive? && (zone.nil? || Fish.find(key)&.zone == zone) }
  end

  RODS = [
    Rod.new(key: "bamboo", name: "Bamboo Rod", zone: "shallow", difficulty: 0, bite: 1.0, bias: 0.0,
            effect: "Shallow water. No modifiers.", unlock: "Default", rule: ALWAYS),
    Rod.new(key: "long", name: "Long Rod", zone: "deep", difficulty: 0, bite: 1.5, bias: 0.0,
            effect: "Deep water. Bites take 1.5x longer.", unlock: "Catch 10 fish",
            rule: ->(counts) { counts.values.sum >= 10 }),
    Rod.new(key: "spinning", name: "Spinning Rod", zone: "shallow", difficulty: -20, bite: 1.0, bias: -0.2,
            effect: "Shallow water. Easier reel-in, lighter fish.", unlock: "Catch 6 species",
            rule: ->(counts) { species(counts) >= 6 }),
    Rod.new(key: "trolling", name: "Trolling Rod", zone: "deep", difficulty: 10, bite: 0.7, bias: 0.2,
            effect: "Deep water. Big fish, fast bites. Harder fights.", unlock: "Catch 8 deep-water species",
            rule: ->(counts) { species(counts, zone: "deep") >= 8 })
  ].freeze

  BAITS = [
    Bait.new(key: "none", name: "No Bait", tier_weights: {}, bite: 1.0, effect: "No modifiers.", unlock: "Default",
             rule: ALWAYS),
    Bait.new(key: "shrimp", name: "Shrimp Bait", tier_weights: { "uncommon" => 2 }, bite: 1.0,
             effect: "Uncommon fish bite twice as often.", unlock: "Catch a Northern Shrimp",
             rule: ->(counts) { counts.fetch("northern_shrimp", 0) >= 1 }),
    Bait.new(key: "lure", name: "Anglerfish Lure", tier_weights: { "common" => 0.5, "rare" => 2 }, bite: 1.0,
             effect: "Rare fish bite more. Common fish bite less.", unlock: "Catch a Humpback Anglerfish",
             rule: ->(counts) { counts.fetch("humpback_anglerfish", 0) >= 1 }),
    Bait.new(key: "squid", name: "Squid Bait", tier_weights: { "legendary" => 3 }, bite: 1.4,
             effect: "Legendary fish bite 3x as often. Slower bites.", unlock: "Catch a Squid",
             rule: ->(counts) { counts.fetch("squid", 0) >= 1 }),
    Bait.new(key: "sardine", name: "Sardine Bait", tier_weights: {}, bite: 0.5,
             effect: "Bites come twice as fast.", unlock: "Catch 3 Sardines",
             rule: ->(counts) { counts.fetch("sardine", 0) >= 3 })
  ].freeze

  def self.rod(key) = RODS.find { |rod| rod.key == key }
  def self.bait(key) = BAITS.find { |bait| bait.key == key }

  # The member's equipped gear, or the defaults when it's unknown or no longer unlocked.
  def self.equipped(user, counts)
    rod = rod(user.fishing_rod)
    bait = bait(user.fishing_bait)
    [ rod&.unlocked?(counts) ? rod : RODS.first, bait&.unlocked?(counts) ? bait : BAITS.first ]
  end
end
