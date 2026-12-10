# frozen_string_literal: true

# The catalogue for the clicker on the tbh islet: what can be bought and what it does. Prices and
# rates follow Cookie Clicker's first eight buildings; each copy of a producer costs 15% more.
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
    Producer.new(key: "universe", name: "tbh universe", blurb: "Every star is a tbh.", cost: 330_000_000, rate: 44_000)
  ].freeze

  # Each tier doubles its producer: [copies owned to unlock, price as a multiple of the producer's, name suffix].
  TIERS = [ [ 1, 10, "polished" ], [ 10, 50, "gilded" ], [ 25, 500, "legendary" ] ].freeze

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
