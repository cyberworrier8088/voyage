# frozen_string_literal: true

class GuestbookSticker < ApplicationRecord
  MARGIN = 0.08

  belongs_to :user
  belongs_to :placer, class_name: "User"

  validates :x, :y, numericality: { greater_than_or_equal_to: 0, less_than_or_equal_to: 1 }
  validates :rotation, numericality: { only_integer: true, greater_than_or_equal_to: -180, less_than_or_equal_to: 180 }
  validates :kind, uniqueness: { scope: %i[user_id placer_id], message: "is already on this page" }
  validate :kind_is_held, on: :create
  validate :page_is_visible, on: :create

  after_create_commit -> {
    Campaigns::Progress.record!(user: placer, kind: :leave_guestbook_sticker, subject: user)
  }, unless: -> { placer_id == user_id }

  scope :bottom_up, -> { order(:updated_at, :id) }
  scope :by_placers_in_good_standing, -> { joins(:placer).merge(User.in_good_standing) }
  scope :with_art, -> { where(kind: Stickers.all.map(&:key)) }
  scope :on_page, -> { with_art.by_placers_in_good_standing.bottom_up.includes(placer: { avatar_attachment: :blob }) }

  def self.clamp(value)
    number = Float(value, exception: false)
    return rand(MARGIN..(1 - MARGIN)).round(4) if number.nil?

    number.clamp(MARGIN, 1 - MARGIN).round(4)
  end

  def self.clamp_rotation(value)
    number = Float(value, exception: false)
    return 0 if number.nil?

    ((number + 180) % 360 - 180).round
  end

  def entry = Stickers.find(kind)

  def movable_by?(someone) = someone.present? && someone == placer

  def removable_by?(someone) = movable_by?(someone) || (someone.present? && someone == user)

  private

  def kind_is_held
    return if placer.present? && Stickers.for(placer).any? { |entry| entry.key == kind }

    errors.add(:base, "You don't have that sticker.")
  end

  def page_is_visible
    errors.add(:base, "That guestbook isn't open.") unless user&.profile_visible?
  end
end
