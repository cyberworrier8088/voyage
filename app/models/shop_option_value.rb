# frozen_string_literal: true

class ShopOptionValue < ApplicationRecord
  belongs_to :shop_item_option

  scope :available, -> { where(available: true) }

  validates :label, presence: true, length: { maximum: 60 }
end
