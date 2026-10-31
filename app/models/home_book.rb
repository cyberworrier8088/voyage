# frozen_string_literal: true

module HomeBook
  PAGES = { "home" => "Home", "weekly" => "Weekly", "activity" => "Activity", "circuit" => "Circuit" }.freeze
  SHEETS = %w[activity circuit].freeze

  STICKER_UNLOCKS = {
    "cecil" => ->(user) { LedgerEntry.exists?(user: user, kind: :onboarding_completed) },
    "annie" => ->(user) { user.shopkeeper_met_at? },
    "logo" => ->(user) { user.projects.real.exists? }
  }.freeze

  def self.locked_stickers(user) = STICKER_UNLOCKS.reject { |_, unlocked| unlocked.call(user) }.keys
end
