# frozen_string_literal: true

# One axis a purchaser picks along ("Colour"), with values underneath it.
# Cosmetic only: a choice here never changes the price.
class ShopItemOption < ApplicationRecord
  belongs_to :shop_item
  has_many :shop_option_values, -> { order(:position) }, dependent: :destroy,
           inverse_of: :shop_item_option

  accepts_nested_attributes_for :shop_option_values, allow_destroy: true,
                                reject_if: ->(attrs) { attrs["label"].blank? }

  validates :name, presence: true, length: { maximum: 60 }
end
