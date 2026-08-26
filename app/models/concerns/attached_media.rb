# frozen_string_literal: true

# One shape of attachment check for the three models that carry uploads
# (devlog media, project screenshot, shop item image): the blob's type must be
# on the list and its size under the cap, judged at the model layer so a direct
# write is checked too, not just the form's `accept` attribute.
#
# The sentences are passed in rather than built, because they are what the
# participant reads and the three attachments do not accept the same things.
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
