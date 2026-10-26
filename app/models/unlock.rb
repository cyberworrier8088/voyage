# frozen_string_literal: true

# One row per cosmetic a user may wear: an avatar part key is "<layer>/<name>", a frame key is the catalogue key.
class Unlock < ApplicationRecord
  belongs_to :user
  belongs_to :source, polymorphic: true, optional: true

  enum :kind, { avatar_part: 0, profile_frame: 1 }, validate: true

  validates :key, presence: true, uniqueness: { scope: %i[user_id kind] }
end
