# frozen_string_literal: true

# One of the four abilities: what it is, what it is worth now, and what has
# been feeding it.
#
# The score is the point-buy number chosen at the character sheet plus every
# point earned since, and the card says which is which. A sheet that shows only
# the total cannot answer "did anything I did actually move this", which is the
# entire question the sheet exists for.
class AbilityCardComponent < Ui::BaseComponent
  # Verdant, because an ability gained is verdant everywhere in this app and a
  # card is not where a colour starts meaning something new.
  TONE = :verdant

  def initialize(key:, name:, description:, base:, earned:, ceiling:, **options)
    @key = key
    @name = name
    @description = description
    @base = base.to_i
    @earned = earned.to_i
    @ceiling = ceiling
    @options = options
  end

  private

  attr_reader :name, :description, :base, :earned, :ceiling

  def score = base + earned

  def wrapper_attrs
    merge_attrs("plate plate-sunken p-4", @options)
  end
end
