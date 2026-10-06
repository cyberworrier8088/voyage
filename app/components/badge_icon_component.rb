# frozen_string_literal: true

class BadgeIconComponent < Ui::BaseComponent
  STAR = Array.new(16) do |i|
    radius = i.even? ? 10 : 4.5
    angle = (i * Math::PI / 8) - (Math::PI / 2)
    "#{(radius * Math.cos(angle)).round(2)},#{(radius * Math.sin(angle)).round(2)}"
  end

  # Campaign glyphs are typed in by admins, so anything not listed here is drawn as text.
  PATHS = {
    "⚑" => "M-6,9 L-6,-9 M-6,-8 C-1,-11 3,-5 8,-8 L8,1 C3,4 -1,-2 -6,1",
    "✎" => "M-7,7 L-6,2 L5,-9 L9,-5 L-2,6 Z M3,-7 L7,-3",
    "✔" => "M-8,0 L-3,6 L8,-7",
    "⚔" => "M-8,-8 L6,6 M8,-8 L-6,6 M3,8 L8,3 M-3,8 L-8,3",
    "✹" => "M#{STAR.join(' L')} Z",
    "✦" => "M0,-10 L2.5,-3 L10,0 L2.5,3 L0,10 L-2.5,3 L-10,0 L-2.5,-3 Z"
  }.freeze

  def initialize(glyph:, rarity: :common, held: true, size: 56)
    @glyph = glyph
    @rarity = rarity
    @held = held
    @size = size
  end

  private

  attr_reader :glyph, :size

  def held? = @held

  def path = PATHS[glyph]

  def classes = class_names("badge-icon", held? ? "badge-icon--#{@rarity}" : "badge-icon--locked")
end
