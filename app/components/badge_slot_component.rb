# frozen_string_literal: true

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

  def tone_class = held? ? "slot--#{entry.rarity}" : "slot--locked"

  def rarity_label = entry.rarity.to_s.capitalize

  # One string for assistive tech: the glyph is decorative, state is otherwise carried by color alone.
  def described_state
    held? ? "#{entry.name}, earned, #{rarity_label}" : "#{entry.name}, locked. #{entry.condition}"
  end
end
