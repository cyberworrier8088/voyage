# frozen_string_literal: true

# Users here are minors, so the project owner can remove a comment without going through staff.
class DevlogComment < ApplicationRecord
  include Mentioning

  belongs_to :devlog
  belongs_to :author, class_name: "User"

  validates :body, presence: { message: "is empty. Write something before you send it." },
            length: { maximum: 500 }
  validate :the_page_is_readable, on: :create

  after_create_commit -> {
    Campaigns::Progress.record!(user: author, kind: :comment_on_project, subject: devlog.project)
  }, unless: -> { author == devlog.user }

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }
  scope :oldest_first, -> { order(:created_at, :id) }

  def removable_by?(someone)
    return false if someone.blank?

    someone == author || someone == devlog.user || someone.can_review?
  end

  def mention_author = author

  def mention_path
    project = devlog.project
    Notification.routes.project_path(project, anchor: "devlog_comment_#{id}")
  end

  private

  def the_page_is_readable
    errors.add(:base, "That page is not accepting notes.") unless devlog&.project&.publicly_viewable?
  end
end
