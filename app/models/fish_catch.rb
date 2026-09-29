# frozen_string_literal: true

class FishCatch < ApplicationRecord
  belongs_to :user

  validates :species, inclusion: { in: -> (_) { Fish.all.map(&:key) } }
  validates :weight_grams, numericality: { only_integer: true, greater_than: 0 }

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }

  def fish = Fish.find(species)

  # The heaviest catch of each species, heaviest first.
  def self.records_for(user)
    where(user: user).select("DISTINCT ON (species) fish_catches.*")
                     .order(:species, weight_grams: :desc).to_a
                     .sort_by { |record| -record.weight_grams }
  end
end
