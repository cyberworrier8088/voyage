# frozen_string_literal: true

class Announcement < ApplicationRecord
  IMAGE_TYPES = %w[image/png image/jpeg image/webp image/gif].freeze
  MAX_IMAGE_BYTES = 5.megabytes
  FEED_LIMIT = 10

  belongs_to :created_by, class_name: "User", optional: true
  has_many_attached :images

  validates :title, presence: true, length: { maximum: 120 }
  validates :body, presence: true
  validate :images_are_small_pictures

  before_save :stamp_published_at, if: :published_changed?

  scope :published, -> { where(published: true) }
  scope :newest_first, -> { order(Arel.sql("COALESCE(published_at, updated_at) DESC"), id: :desc) }

  # Admins see their drafts in the feed too, so they can proof one before publishing it.
  def self.feed_for(user)
    scope = user&.admin? ? all : published
    scope.includes(:created_by).newest_first.limit(FEED_LIMIT).to_a
  end

  def self.unread_for?(user, announcements)
    return false if user.nil?

    latest = announcements.select(&:published?).filter_map(&:published_at).max
    latest.present? && (user.announcements_read_at.nil? || user.announcements_read_at < latest)
  end

  def draft? = !published?

  def body_html = MarkdownText.render_announcement(body)

  private

  # Only stamped the first time, so republishing after a draft edit keeps the original date.
  def stamp_published_at
    self.published_at ||= Time.current if published?
  end

  def images_are_small_pictures
    images.each do |image|
      errors.add(:images, "must be PNG, JPEG, WebP or GIF") unless image.blob.content_type.in?(IMAGE_TYPES)
      errors.add(:images, "must be under #{MAX_IMAGE_BYTES / 1.megabyte} MB each") if image.blob.byte_size.to_i > MAX_IMAGE_BYTES
    end
  end
end
