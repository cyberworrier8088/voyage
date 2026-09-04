# frozen_string_literal: true

# A public note on another person's page, signed by character name.
# Users here are minors, so the page owner must be able to remove a comment
# without going through staff — hence removable_by? below.
class ProfileComment < ApplicationRecord
  belongs_to :user # the page
  belongs_to :author, class_name: "User" # who wrote it

  validates :body, presence: true, length: { maximum: 500 }
  # A page nobody can read shouldn't be writable either, or a hidden page
  # becomes a private inbox.
  validate :the_page_is_readable, on: :create

  # Own-page notes don't count: the step means talking to someone else.
  after_create_commit -> {
    Campaigns::Progress.record!(user: author, kind: :comment_on_profile, subject: user)
  }, unless: -> { author == user }

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }

  def removable_by?(someone)
    return false if someone.blank?

    someone == author || someone == user || someone.can_review?
  end

  private

  def the_page_is_readable
    errors.add(:base, "That page is not accepting notes.") unless user&.profile_visible?
  end
end
