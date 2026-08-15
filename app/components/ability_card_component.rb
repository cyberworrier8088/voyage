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

  def initialize(key:, name:, description:, base:, earned:, ceiling:, compact: false, **options)
    @key = key
    @name = name
    @description = description
    @base = base.to_i
    @earned = earned.to_i
    @ceiling = ceiling
    @compact = compact
    @options = options
  end

  private

  attr_reader :name, :description, :base, :earned, :ceiling

  def score = base + earned

  # The public page draws these four in the panel that already holds the
  # portrait and the standing, so the card sheds everything that is a note to
  # the person it belongs to: the description of what the ability means, the
  # breakdown of chosen against earned, and the plate under it. A stranger
  # wants the number and the meter. The owner's own sheet keeps all of it.
  def compact? = @compact

  def wrapper_attrs
    merge_attrs(compact? ? "" : "plate plate-sunken p-4", @options)
  end
end
