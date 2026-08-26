# frozen_string_literal: true

# One badge somebody holds. The interesting half is the catalogue in `Badges`;
# this is the row that says they have it.
class Badge < ApplicationRecord
  # How many a participant may put on display. Two or three, and the choice is
  # half the fun. A grid where everything is pinned is a grid where nothing is
  # chosen.
  PIN_LIMIT = 3

  belongs_to :user

  validates :key, presence: true, inclusion: { in: Badges::KEYS },
            uniqueness: { scope: :user_id }

  scope :pinned, -> { where.not(pinned_at: nil).order(:pinned_at) }
  scope :newest_first, -> { order(created_at: :desc, id: :desc) }

  # Earning one is a fact, not an opinion. Pinning is a choice and stays
  # editable, so this is the only column that ever moves.
  def readonly? = false

  def entry = Badges.find(key)

  def name = entry&.name || key.humanize

  def rarity = entry&.rarity || :common

  def glyph = entry&.glyph || "✦"

  def condition = entry&.condition

  def pinned? = pinned_at.present?

  # Refused rather than silently bumping the oldest: quietly unpinning
  # something somebody chose is worse than saying the shelf is full.
  # Counted under the user's row lock, or two tabs pinning together could
  # both pass the limit check and leave four pinned.
  def pin!
    user.with_lock do
      return true if reload.pinned?
      return false if user.badges.pinned.count >= PIN_LIMIT

      update!(pinned_at: Time.current)
    end
    true
  end

  def unpin! = update!(pinned_at: nil)
end
