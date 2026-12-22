# frozen_string_literal: true

# A message from staff to a member (reply: false) or a member's answer to it (reply: true). read_at is
# read by the recipient: the member for staff messages, staff for replies.
class StaffMessage < ApplicationRecord
  MAX_LENGTH = 2_000

  belongs_to :user
  belongs_to :author, class_name: "User", optional: true

  validate :body_fits

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }
  scope :replies, -> { where(reply: true) }
  scope :from_staff, -> { where(reply: false) }
  scope :unread, -> { where(read_at: nil) }

  def read? = read_at.present?

  private

  def body_fits
    if body.blank?
      errors.add(:base, "Write a message first.")
    elsif body.length > MAX_LENGTH
      errors.add(:base, "Keep it under #{MAX_LENGTH} characters.")
    end
  end
end
