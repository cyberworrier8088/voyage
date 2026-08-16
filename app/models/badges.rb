# frozen_string_literal: true

# Every badge, what earns it, and how rare it is meant to look. One list,
# because the pass that grants them, the grid that draws the locked slots, the
# rarity styling and the copy on a locked slot all have to agree.
#
# `condition` is the words on a locked slot and `earned` is the code, on
# adjacent lines so drift is visible rather than discoverable.
module Badges
  # A real visual axis and not a label: see BadgeSlotComponent, where each tier
  # gets a different card, glow and weight of frame.
  RARITIES = %i[common rare legendary].freeze

  Entry = Data.define(:key, :name, :condition, :rarity, :glyph, :earned)

  CATALOGUE = [
    Entry.new(
      key: "first_ship", name: "First Light",
      condition: "Ship your first submission.",
      rarity: :common, glyph: "⚑",
      earned: ->(user) { LedgerEntry.exists?(user: user, kind: :shipped) }
    ),
    Entry.new(
      key: "first_devlog", name: "Keeping Notes",
      condition: "Get one devlog checked and counted.",
      rarity: :common, glyph: "✎",
      earned: ->(user) { LedgerEntry.exists?(user: user, kind: :devlogged) }
    ),
    Entry.new(
      key: "approved", name: "Signed Off",
      condition: "Have a submission approved.",
      rarity: :rare, glyph: "✔",
      earned: ->(user) { LedgerEntry.exists?(user: user, kind: :approved) }
    ),
    Entry.new(
      key: "five_ships", name: "Steady Hand",
      condition: "Ship five submissions.",
      rarity: :rare, glyph: "⚔",
      earned: ->(user) { LedgerEntry.where(user: user, kind: :shipped).count >= 5 }
    ),
    Entry.new(
      key: "streak_30", name: "Thirty Days",
      condition: "Keep a streak going for thirty days.",
      # The only legendary one: the tier means nothing if three badges wear it.
      rarity: :legendary, glyph: "✹",
      earned: ->(user) { user.longest_streak_days >= 30 }
    )
  ].freeze

  BY_KEY = CATALOGUE.index_by(&:key).freeze
  KEYS = CATALOGUE.map(&:key).freeze

  def self.find(key) = BY_KEY[key.to_s]

  # Safe to call at any time: it only ever adds.
  def self.refresh!(user)
    held = user.badges.pluck(:key).to_set

    CATALOGUE.filter_map do |entry|
      next if held.include?(entry.key)
      next unless entry.earned.call(user)

      # `find_or_create_by!`: two requests landing at once both pass the check
      # above, and the second should get the row rather than an index violation.
      user.badges.find_or_create_by!(key: entry.key)
    end
  end
end
