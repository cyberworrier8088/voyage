# frozen_string_literal: true

# One badge somebody holds. The interesting half is the catalogue in `Badges`;
# this is the row that says they have it.
class Badge < ApplicationRecord
  PIN_LIMIT = 3

  belongs_to :user

  validates :key, presence: true, uniqueness: { scope: :user_id }
  validate :the_key_is_known

  scope :pinned, -> { where.not(pinned_at: nil).order(:pinned_at) }
  scope :newest_first, -> { order(created_at: :desc, id: :desc) }

  # pinned_at is the only column that ever changes after creation.
  def readonly? = false

  def entry = Badges.find(key)

  def name = entry&.name || key.humanize

  def rarity = entry&.rarity || :common

  def glyph = entry&.glyph || "✦"

  def condition = entry&.condition

  def pinned? = pinned_at.present?

  # Refuses past PIN_LIMIT rather than auto-unpinning the oldest. Counted
  # under the user's row lock so two concurrent pins can't both pass the
  # check and exceed the limit.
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

  # The catalogue, or a campaign's admin-configured badge (`campaign_<id>`).
  def the_key_is_known
    return if Badges.find(key).present?

    errors.add(:key, "is not a badge anyone can hold")
  end
end
