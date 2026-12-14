# frozen_string_literal: true

class DevlogDraft < ApplicationRecord
  include AttachedMedia

  belongs_to :project

  has_many_attached :media do |attachable|
    attachable.variant :display, **Devlog::DISPLAY_VARIANT, preprocessed: :media_resizable?
  end

  validates :body, length: { maximum: Devlog::BODY_MAX }
  validates :link, length: { maximum: 2_000 }
  validates :lapse_ids, length: { maximum: 50 }
  validate { errors.add(:lapse_ids, :invalid) if lapse_ids.any? { |id| id.length > 100 } }
  validates_attached_media :media, types: Devlog::MEDIA_TYPES, max_bytes: Devlog::MEDIA_MAX_BYTES,
                           type_message: "must be an image (PNG, JPEG, GIF, WebP, AVIF) " \
                                         "or a video (MP4, WebM, MOV)",
                           size_message: "must each be smaller than %{mb}MB",
                           max_count: Devlog::MEDIA_MAX_COUNT, count_message: "can have at most %{count} files"

  # Two tabs can create the first draft at once; the unique index lets only one win.
  def self.for(project)
    project.devlog_draft || project.create_devlog_draft!
  rescue ActiveRecord::RecordNotUnique
    project.reload_devlog_draft
  end

  def media_resizable? = media.attachments.any? { |item| item.blob&.content_type.in?(RESIZABLE_TYPES) }

  def blank_contents? = body.blank? && link.blank? && lapse_ids.empty? && !media.attached?

  # The posted devlog shares these blobs, so they are detached instead of purged.
  def destroy_keeping_media!
    transaction do
      media.detach
      destroy!
    end
  end
end
