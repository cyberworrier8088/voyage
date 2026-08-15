# frozen_string_literal: true

# One tile in the badge grid: either a badge somebody holds, or the sealed slot
# where it will go.
#
# The same component draws both on purpose. A held badge and its empty socket
# are the same shape in the same position, so earning one is a tile changing
# rather than a grid rearranging — and a participant scanning the grid can see
# what is left without the layout moving under them.
#
# The unlock condition is on the sealed slot in plain words. Hiding it would be
# obstruction: a row of question marks is a wall, and the point of a sealed
# slot is that it reads as a checklist.
class BadgeSlotComponent < Ui::BaseComponent
  def initialize(entry:, badge: nil, pinnable: false, **options)
    @entry = entry
    @badge = badge
    @pinnable = pinnable
    @options = options
  end

  private

  attr_reader :entry, :badge

  def held? = badge.present?

  def pinned? = badge&.pinned? || false

  def pinnable? = @pinnable && held?

  def wrapper_attrs
    merge_attrs([ "slot", tone_class, "flex flex-col items-center p-4 text-center" ], @options)
  end

  # Rarity only shows on a badge somebody has. A sealed slot is sealed first —
  # showing how rare a thing you have not earned is would make the grid a
  # ranking of what you are missing.
  def tone_class = held? ? "slot--#{entry.rarity}" : "slot--sealed"

  def rarity_label = entry.rarity.to_s.capitalize

  # Everything the tile says, as one string for assistive tech, because the
  # glyph is decorative and the state is carried by colour and hatching.
  def described_state
    held? ? "#{entry.name}, earned, #{rarity_label}" : "#{entry.name}, sealed. #{entry.condition}"
  end
end
