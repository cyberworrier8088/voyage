# frozen_string_literal: true

# Shared type/size validation for the three upload-carrying models (devlog
# media, project screenshot, shop item image). Enforced at the model layer,
# not just the form's `accept` attribute, so a direct write is checked too.
# Messages are passed in since each attachment accepts different types.
module AttachedMedia
  extend ActiveSupport::Concern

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
