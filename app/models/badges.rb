# frozen_string_literal: true

# One list drives grant logic, the locked-slot grid, rarity styling, and
# copy. `condition` (locked-slot text) sits next to `earned` (the check) so
# they can't drift apart unnoticed.
module Badges
  # See BadgeSlotComponent: each tier gets distinct card/glow/frame styling.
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
      condition: "Get one devlog approved.",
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
      rarity: :legendary, glyph: "✹",
      earned: ->(user) { user.longest_streak_days >= 30 }
    )
  ].freeze

  BY_KEY = CATALOGUE.index_by(&:key).freeze
  KEYS = CATALOGUE.map(&:key).freeze

  # Catalogue first; `campaign_<id>` keys resolve to that campaign's
  # admin-configured badge, so held campaign badges render with no special
  # casing anywhere.
  def self.find(key)
    BY_KEY[key.to_s] || campaign_entry(key.to_s)
  end

  def self.campaign_entry(key)
    id = key[/\Acampaign_(\d+)\z/, 1]
    return nil unless id

    Campaign.find_by(id: id)&.badge_entry
  end
  private_class_method :campaign_entry

  # Only ever adds, safe to call anytime.
  def self.refresh!(user)
    held = user.badges.pluck(:key).to_set

    CATALOGUE.filter_map do |entry|
      next if held.include?(entry.key)
      next unless entry.earned.call(user)

      # find_or_create_by!: a concurrent duplicate call should get the row,
      # not an index violation.
      user.badges.find_or_create_by!(key: entry.key)
    end
  end
end
