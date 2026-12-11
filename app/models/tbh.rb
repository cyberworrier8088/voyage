# frozen_string_literal: true

# The catalogue for the clicker on the tbh islet: what can be bought and what it does. Prices and
# rates follow Cookie Clicker's buildings; each copy of a producer costs 15% more.
module Tbh
  COST_GROWTH = 1.15

  Producer = Data.define(:key, :name, :blurb, :cost, :rate)
  Upgrade = Data.define(:key, :name, :blurb, :cost, :producer, :owned, :clicks, :effect) do
    def initialize(producer: nil, owned: nil, clicks: nil, **rest) = super
  end

  PRODUCERS = [
    Producer.new(key: "plush", name: "tbh plush", blurb: "A soft little tbh that keeps you company.", cost: 15, rate: 0.1),
    Producer.new(key: "pile", name: "tbh pile", blurb: "A heap of tbhs. They make more tbhs.", cost: 100, rate: 1),
    Producer.new(key: "forum", name: "tbh forum", blurb: "Members post about tbhs all day long.", cost: 1_100, rate: 8),
    Producer.new(key: "shrine", name: "tbh shrine", blurb: "Visitors leave tbhs as offerings.", cost: 12_000, rate: 47),
    Producer.new(key: "factory", name: "tbh factory", blurb: "Stamps out tbhs on a never-ending belt.", cost: 130_000, rate: 260),
    Producer.new(key: "moon", name: "tbh moon", blurb: "A whole moon made of tbhs.", cost: 1_400_000, rate: 1_400),
    Producer.new(key: "portal", name: "tbh portal", blurb: "Pulls in tbhs from other worlds.", cost: 20_000_000, rate: 7_800),
    Producer.new(key: "universe", name: "tbh universe", blurb: "Every star is a tbh.", cost: 330_000_000, rate: 44_000),
    Producer.new(key: "multiverse", name: "tbh multiverse", blurb: "Every other universe is full of tbhs too.", cost: 5.1e9, rate: 260_000),
    Producer.new(key: "timeline", name: "tbh timeline", blurb: "Every year that ever happened has more tbhs in it.", cost: 7.5e10, rate: 1.6e6),
    Producer.new(key: "dream", name: "tbh dream", blurb: "Everyone who falls asleep dreams of tbhs.", cost: 1e12, rate: 1e7),
    Producer.new(key: "paradox", name: "tbh paradox", blurb: "A tbh that made itself, which made it.", cost: 1.4e13, rate: 6.5e7),
    Producer.new(key: "myth", name: "tbh myth", blurb: "Every story ever told turns out to be about a tbh.", cost: 1.7e14, rate: 4.3e8),
    Producer.new(key: "law", name: "tbh law", blurb: "A rule of physics says there must be more tbhs.", cost: 2.1e15, rate: 2.9e9),
    Producer.new(key: "number", name: "tbh number", blurb: "Counting higher always ends at another tbh.", cost: 2.6e16, rate: 2.1e10),
    Producer.new(key: "void", name: "tbh void", blurb: "Where nothing was, a tbh is.", cost: 3.1e17, rate: 1.5e11),
    Producer.new(key: "idea", name: "tbh idea", blurb: "Just thinking of a tbh makes one.", cost: 7.1e18, rate: 1.1e12),
    Producer.new(key: "reality", name: "tbh reality", blurb: "The world itself agrees to be tbhs.", cost: 1.2e20, rate: 8.3e12),
    Producer.new(key: "eternity", name: "tbh eternity", blurb: "Forever is full of tbhs, and it's still going.", cost: 1.9e21, rate: 6.4e13),
    Producer.new(key: "everything", name: "tbh everything", blurb: "There's nothing left that isn't a tbh.", cost: 2.7e22, rate: 5.1e14)
  ].freeze

  # Each tier doubles its producer: [copies owned to unlock, price as a multiple of the producer's, name suffix].
  # Saves store upgrades as "<producer>_<tier>", so tiers and producers are only ever appended.
  TIERS = [
    [ 1, 10, "polished" ], [ 10, 50, "gilded" ], [ 25, 500, "legendary" ], [ 50, 5e4, "radiant" ],
    [ 100, 5e6, "mythic" ], [ 150, 5e8, "celestial" ], [ 200, 5e11, "eternal" ], [ 250, 5e14, "transcendent" ]
  ].freeze

  CLICK_UPGRADES = [
    Upgrade.new(key: "click_1", name: "Firm clicks", blurb: "Each click earns double.", cost: 100, clicks: 100, effect: "double_click"),
    Upgrade.new(key: "click_2", name: "Steady hands", blurb: "Each click earns double again.", cost: 1_000, clicks: 500, effect: "double_click"),
    Upgrade.new(key: "click_3", name: "Helping paws", blurb: "Each click also earns 1% of your tbhs per second.", cost: 50_000, clicks: 2_000, effect: "rate_click"),
    Upgrade.new(key: "click_4", name: "Many paws", blurb: "Each click earns another 1% of your tbhs per second.", cost: 5_000_000, clicks: 10_000, effect: "rate_click")
  ].freeze

  PRODUCER_UPGRADES = PRODUCERS.flat_map do |producer|
    TIERS.each_with_index.map do |(owned, multiple, suffix), tier|
      Upgrade.new(key: "#{producer.key}_#{tier + 1}", name: "#{producer.name} (#{suffix})", blurb: "Doubles the tbhs from #{producer.name}.",
                  cost: producer.cost * multiple, producer: producer.key, owned: owned, effect: "double_producer")
    end
  end.freeze

  UPGRADES = (PRODUCER_UPGRADES + CLICK_UPGRADES).freeze

  def self.producer(key) = PRODUCERS.find { |producer| producer.key == key }

  def self.upgrade(key) = UPGRADES.find { |upgrade| upgrade.key == key }
end
