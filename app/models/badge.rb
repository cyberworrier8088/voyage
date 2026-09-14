# frozen_string_literal: true

class Badge < ApplicationRecord
  PIN_LIMIT = 3

  belongs_to :user

  validates :key, presence: true, uniqueness: { scope: :user_id }
  validate :the_key_is_known

  scope :pinned, -> { where.not(pinned_at: nil).order(:pinned_at) }
  scope :newest_first, -> { order(created_at: :desc, id: :desc) }

  def readonly? = false

  def entry = Badges.find(key)

  def name = entry&.name || key.humanize

  def rarity = entry&.rarity || :common

  def glyph = entry&.glyph || "✦"

  def condition = entry&.condition

  def pinned? = pinned_at.present?

  # Refuses past PIN_LIMIT rather than auto-unpinning the oldest; counted under the user's row lock so two concurrent pins can't both pass the check.
  def pin!
    user.with_lock do
      return true if reload.pinned?
      return false if user.badges.pinned.count >= PIN_LIMIT

      update!(pinned_at: Time.current)
    end
    true
  end

  def unpin! = update!(pinned_at: nil)

  private

  def the_key_is_known
    return if Badges.find(key).present?

    errors.add(:key, "is not a badge anyone can hold")
  end
end
