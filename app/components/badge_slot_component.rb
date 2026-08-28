# frozen_string_literal: true

# One tile in the badge grid: either a held badge, or its locked slot.
#
# Same component for both, on purpose: held and locked render at the same
# shape and position, so earning a badge is a tile changing rather than the
# grid rearranging. A locked slot shows its unlock condition in plain text
# rather than hiding it, so the grid reads as a checklist.
class BadgeSlotComponent < Ui::BaseComponent
  def initialize(entry:, badge: nil, pinnable: false)
    @entry = entry
    @badge = badge
    @pinnable = pinnable
  end

  private

  attr_reader :entry, :badge

  def held? = badge.present?

  def pinned? = badge&.pinned? || false

  def pinnable? = @pinnable && held?

  def wrapper_class = class_names("slot", tone_class, "flex flex-col items-center p-4 text-center")

  # Rarity only shows once earned — showing it on a locked slot would turn
  # the grid into a ranking of what's missing.
  def tone_class = held? ? "slot--#{entry.rarity}" : "slot--locked"

  def rarity_label = entry.rarity.to_s.capitalize

  # One string for assistive tech: the glyph is decorative, state is
  # otherwise carried by color/hatching alone.
  def described_state
    held? ? "#{entry.name}, earned, #{rarity_label}" : "#{entry.name}, locked. #{entry.condition}"
  end
end
