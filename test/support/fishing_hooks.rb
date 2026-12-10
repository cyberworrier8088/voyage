# frozen_string_literal: true

module FishingHooks
  # Every cast inside the block hooks this fish, and its movement follows this seed.
  def hooking(fish, seed:)
    find = Fish.method(:find)
    roll = Fish.method(:roll)
    new_seed = FishingReel.method(:new_seed)
    Fish.define_singleton_method(:find) { |key| key == fish.key ? fish : find.call(key) }
    Fish.define_singleton_method(:roll) { |**| fish }
    FishingReel.define_singleton_method(:new_seed) { seed }
    yield
  ensure
    Fish.define_singleton_method(:find, find)
    Fish.define_singleton_method(:roll, roll)
    FishingReel.define_singleton_method(:new_seed, new_seed)
  end
end
