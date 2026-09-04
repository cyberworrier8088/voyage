# frozen_string_literal: true

# A public note on somebody's project page. Same rules as ProfileComment:
# users here are minors, so the project owner can remove a comment without
# going through staff.
class ProjectComment < ApplicationRecord
  belongs_to :project
  belongs_to :author, class_name: "User"

  validates :body, presence: true, length: { maximum: 500 }
  # A page nobody can read shouldn't be writable either.
  validate :the_page_is_readable, on: :create

  # Notes on your own project don't count: the step means talking to someone else.
  after_create_commit -> {
    Campaigns::Progress.record!(user: author, kind: :comment_on_project, subject: project)
  }, unless: -> { author == project.user }

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }

  def removable_by?(someone)
    return false if someone.blank?

    someone == author || someone == project.user || someone.can_review?
  end

  private

  def the_page_is_readable
    errors.add(:base, "That page is not accepting notes.") unless project&.publicly_viewable?
  end
end
