# frozen_string_literal: true

class StickerGrant < ApplicationRecord
  belongs_to :user
  belongs_to :source, polymorphic: true, optional: true
  belongs_to :actor, class_name: "User", optional: true

  validates :key, inclusion: { in: ->(_) { Stickers.special_keys }, message: "is not a sticker anyone can hold" },
            uniqueness: { scope: :user_id }

  def entry = Stickers.find(key)
end
