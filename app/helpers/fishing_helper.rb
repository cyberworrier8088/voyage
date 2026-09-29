# frozen_string_literal: true

module FishingHelper
  def fish_weight(grams)
    grams < 1000 ? "#{grams} g" : "#{format('%.2f', grams / 1000.0)} kg"
  end
end
