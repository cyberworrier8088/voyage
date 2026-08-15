# frozen_string_literal: true

# The catalogue. Every badge that exists, what earns it, and how rare it is
# meant to look.
#
# One list, in one file, because four things have to agree on it: the pass that
# awards them, the grid that draws the sealed slots, the rarity styling, and
# the copy on the seal. A badge whose unlock condition is written in one place
# and checked in another is a badge that lies to somebody.
#
# The conditions are deliberately readable as sentences. `condition` is the
# words shown on a sealed slot and `earned?` is the code, and they sit on
# adjacent lines so drift is visible rather than discoverable.
module Badges
  # How rare a badge is *meant* to look. A badge nobody can tell is rare is not
  # a flex, so this is a real visual axis and not a label: see
  # BadgeSlotComponent, where each tier gets a different plate, a different
  # glow and a different weight of frame.
  RARITIES = %i[common rare legendary].freeze

  Entry = Data.define(:key, :name, :condition, :rarity, :glyph, :earned)

  # `earned` takes a user and answers yes or no. Nothing in here writes.
  CATALOGUE = [
    Entry.new(
      key: "first_ship", name: "First Light",
      condition: "Ship your first submission.",
      rarity: :common, glyph: "⚑",
      earned: ->(user) { Award.exists?(user: user, kind: :shipped) }
    ),
    Entry.new(
      key: "first_devlog", name: "Keeping Notes",
      condition: "Get one devlog checked and counted.",
      rarity: :common, glyph: "✎",
      earned: ->(user) { Award.exists?(user: user, kind: :devlogged) }
    ),
    Entry.new(
      key: "approved", name: "Signed Off",
      condition: "Have a submission approved.",
      rarity: :rare, glyph: "✔",
      earned: ->(user) { Award.exists?(user: user, kind: :approved) }
    ),
    Entry.new(
      key: "five_ships", name: "Steady Hand",
      condition: "Ship five submissions.",
      rarity: :rare, glyph: "⚔",
      earned: ->(user) { Award.where(user: user, kind: :shipped).count >= 5 }
    ),
    Entry.new(
      key: "streak_30", name: "Thirty Days",
      condition: "Keep a streak going for thirty days.",
      # The only legendary one, and it should stay that way for a while: the
      # tier means nothing if three badges wear it.
      rarity: :legendary, glyph: "✹",
      earned: ->(user) { user.longest_streak_days >= 30 }
    )
  ].freeze

  BY_KEY = CATALOGUE.index_by(&:key).freeze
  KEYS = CATALOGUE.map(&:key).freeze

  def self.find(key) = BY_KEY[key.to_s]

  # Everything a participant has qualified for but does not have a row for yet.
  # Called after anything that could have moved a condition; safe to call at
  # any other time too, because it only ever adds.
  def self.refresh!(user)
    held = user.badges.pluck(:key).to_set

    CATALOGUE.filter_map do |entry|
      next if held.include?(entry.key)
      next unless entry.earned.call(user)

      # `find_or_create_by!` rather than `create!`: two requests landing at once
      # both pass the check above, and the second one should get the existing
      # row rather than a unique-index violation.
      user.badges.find_or_create_by!(key: entry.key)
    end
  end
end
