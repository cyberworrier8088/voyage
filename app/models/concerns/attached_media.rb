# frozen_string_literal: true

# Enforced at the model layer, not just the form's `accept` attribute, so a direct write is checked too.
module AttachedMedia
  extend ActiveSupport::Concern

  # GIFs would lose their animation, and the image's libvips may not read AVIF, so both are shown as uploaded.
  RESIZABLE_TYPES = %w[image/png image/jpeg image/webp].freeze

  DISPLAY_PRELOAD = { blob: { variant_records: { image_attachment: :blob } } }.freeze

  def resizable_attachment?(name) = public_send(name).blob&.content_type.in?(RESIZABLE_TYPES)

  # An unprocessed variant keeps the redirect route so image processing never runs inside a page render.
  def attachment_for_display(name, variant = nil)
    attachment = public_send(name)
    resized = variant && resizable_attachment?(name)
    media = resized ? attachment.variant(variant) : attachment
    return media unless attachment.blob&.service&.public?

    resized ? (media.image&.url || media) : media.url
  end

  class_methods do
    def validates_attached_media(name, types:, max_bytes:, type_message:, size_message:)
      validate do
        attachment = public_send(name)
        next unless attachment.attached?

        unless attachment.blob.content_type.in?(types)
          errors.add(name, type_message)
        end

        if attachment.blob.byte_size.to_i > max_bytes
          errors.add(name, format(size_message, mb: max_bytes / 1.megabyte))
        end
      end
    end
  end
end
