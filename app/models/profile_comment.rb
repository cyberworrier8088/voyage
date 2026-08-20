# frozen_string_literal: true

# A note somebody left on another person's page.
#
# Public, signed by a character name, and readable by anybody who can read the
# page it is on. That is the whole reason for the length cap and for who is
# allowed to remove one: these are minors, and a public wall anybody can write
# on needs the person it is about to be able to clear it without asking staff.
class ProfileComment < ApplicationRecord
  # The page.
  belongs_to :user
  # The person who wrote it.
  belongs_to :author, class_name: "User"

  validates :body, presence: true, length: { maximum: 500 }
  # Not a rule about taste. A page nobody can read is a page nobody may write
  # on either, or a hidden page becomes a private inbox.
  validate :the_page_is_readable, on: :create

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }

  # The author, the person whose page it is, and staff. Three people rather
  # than one, because the author regrets it, the owner does not want it, and
  # staff answer for what the site shows.
  def removable_by?(someone)
    return false if someone.blank?

    someone == author || someone == user || someone.can_review?
  end

  private

  def the_page_is_readable
    errors.add(:base, "That page is not accepting notes.") unless user&.profile_visible?
  end
end
