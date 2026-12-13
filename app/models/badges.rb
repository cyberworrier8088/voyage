# frozen_string_literal: true

module Badges
  RARITIES = %i[common rare legendary].freeze

  # `progress` returns [done, total] for a locked badge's bar; `earned` is the actual test.
  Entry = Data.define(:key, :name, :condition, :rarity, :glyph, :earned, :progress) do
    def initialize(progress: nil, **rest) = super

    def progress_for(user)
      return nil if progress.nil?

      done, total = progress.call(user)
      [ done.clamp(0, total), total ]
    end
  end

  CATALOGUE = [
    Entry.new(
      key: "first_ship", name: "First Light",
      condition: "Ship your first project.",
      rarity: :common, glyph: "⚑",
      earned: ->(user) { LedgerEntry.exists?(user: user, kind: :shipped) },
      progress: ->(user) { [ LedgerEntry.where(user: user, kind: :shipped).count, 1 ] }
    ),
    Entry.new(
      key: "first_devlog", name: "Keeping Notes",
      condition: "Get one devlog approved and through the fraud team's check.",
      rarity: :common, glyph: "✎",
      earned: ->(user) { LedgerEntry.exists?(user: user, kind: :devlogged) },
      progress: ->(user) { [ LedgerEntry.where(user: user, kind: :devlogged).count, 1 ] }
    ),
    Entry.new(
      key: "approved", name: "Signed Off",
      condition: "Have a project approved and through the fraud team's check.",
      rarity: :rare, glyph: "✔",
      earned: ->(user) { LedgerEntry.exists?(user: user, kind: :approved) },
      progress: ->(user) { [ LedgerEntry.where(user: user, kind: :approved).count, 1 ] }
    ),
    Entry.new(
      key: "five_ships", name: "Steady Hand",
      condition: "Ship five projects.",
      rarity: :rare, glyph: "⚔",
      earned: ->(user) { LedgerEntry.where(user: user, kind: :shipped).count >= 5 },
      progress: ->(user) { [ LedgerEntry.where(user: user, kind: :shipped).count, 5 ] }
    ),
    Entry.new(
      key: "streak_30", name: "Thirty Days",
      condition: "Keep a streak going for thirty days.",
      rarity: :legendary, glyph: "✹",
      earned: ->(user) { user.longest_streak_days >= 30 },
      progress: ->(user) { [ user.longest_streak_days, 30 ] }
    )
  ].freeze

  BY_KEY = CATALOGUE.index_by(&:key).freeze
  KEYS = CATALOGUE.map(&:key).freeze

  def self.find(key)
    BY_KEY[key.to_s] || campaign_entry(key.to_s)
  end

  def self.campaign_entry(key)
    id = key[/\Acampaign_(\d+)\z/, 1]
    return nil unless id

    Campaign.find_by(id: id)&.badge_entry
  end
  private_class_method :campaign_entry

  def self.refresh!(user)
    held = user.badges.pluck(:key).to_set

    CATALOGUE.filter_map do |entry|
      next if held.include?(entry.key)
      next unless entry.earned.call(user)

      # find_or_create_by!: a concurrent duplicate call should get the row, not an index violation.
      user.badges.find_or_create_by!(key: entry.key)
    end
  end
end
