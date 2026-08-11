# frozen_string_literal: true

# A submission. Belongs to exactly one user, carries exactly one screenshot,
# and links to any number of Hackatime projects as evidence of effort.
class Project < ApplicationRecord
  SCREENSHOT_TYPES = %w[image/png image/jpeg image/gif image/webp image/avif].freeze
  SCREENSHOT_MAX_BYTES = 10.megabytes

  belongs_to :user
  has_many :hackatime_links, dependent: :destroy
  has_one_attached :screenshot

  accepts_nested_attributes_for :hackatime_links, allow_destroy: true

  validates :title, presence: true, length: { maximum: 120 }
  validates :description, presence: true, length: { maximum: 5_000 }
  # Anchored at both ends. `\A` alone would accept
  # "https://ok.example\njavascript:alert(1)" — Ruby's ^/$ and a bare \A match
  # per line, so a newline is enough to smuggle a second scheme past it.
  validates :repo_url, :demo_url, allow_blank: true,
            format: { with: %r{\Ahttps?://[^\s]+\z}i,
                      message: "must be a single http:// or https:// URL" }
  validates :screenshot, presence: true

  validate :screenshot_must_be_an_image
  validate :submissions_must_be_unlocked

  scope :newest_first, -> { order(created_at: :desc) }

  # Total counted Hackatime seconds across every linked project. Reads only
  # cached values — refreshing is Hackatime::Refresher's job, so rendering a
  # page never blocks on the network.
  def counted_seconds = hackatime_links.sum(:counted_seconds)

  def counted_hours = (counted_seconds / 3600.0).round(1)

  # Safe to hand to image_tag. `attached?` alone is not: after a failed save
  # the upload is attached in memory with no blob row, and asking it for a URL
  # raises "Cannot get a signed_id for a new record".
  def screenshot_viewable? = screenshot.attachment&.persisted? || false

  # Set by the controller when an admin is acting, so admins can still fix a
  # submission after the deadline. Participants cannot.
  #
  # Single-use on purpose: it clears after the save it was set for, so a
  # long-lived object cannot carry an admin's bypass into a later, unrelated
  # write.
  attr_accessor :bypass_submission_lock

  after_save { self.bypass_submission_lock = false }

  private

  # `presence` above catches a missing file; this catches a wrong one. Both
  # run at the model layer so a direct API call is checked too, not just the
  # form's `accept` attribute.
  def screenshot_must_be_an_image
    return unless screenshot.attached?

    unless screenshot.blob.content_type.in?(SCREENSHOT_TYPES)
      errors.add(:screenshot, "must be an image (PNG, JPEG, GIF, WebP or AVIF)")
    end

    if screenshot.blob.byte_size.to_i > SCREENSHOT_MAX_BYTES
      errors.add(:screenshot, "must be smaller than #{SCREENSHOT_MAX_BYTES / 1.megabyte}MB")
    end
  end

  # Enforced on the record, not just in the controller, so nothing can write
  # a submission while the round is closed — including console work and any
  # future API endpoint.
  def submissions_must_be_unlocked
    return if bypass_submission_lock
    return unless Setting.submissions_locked?

    errors.add(:base, Setting.current.default_locked_message)
  end
end
