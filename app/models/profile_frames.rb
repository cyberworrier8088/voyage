# frozen_string_literal: true

# Each key has a .profile-card__frame--<key> rule in application.css.
module ProfileFrames
  Entry = Data.define(:key, :name)

  CATALOGUE = [
    Entry.new(key: "brass", name: "Brass Ring"),
    Entry.new(key: "vine", name: "Vine Wreath"),
    Entry.new(key: "tide", name: "Tide Ring"),
    Entry.new(key: "ember", name: "Ember Ring")
  ].freeze

  BY_KEY = CATALOGUE.index_by(&:key).freeze
  KEYS = CATALOGUE.map(&:key).freeze

  def self.find(key) = BY_KEY[key.to_s]
end
