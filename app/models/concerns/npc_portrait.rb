# frozen_string_literal: true

# The character who speaks a campaign's lines in the region panel: a name and an optional portrait.
module NpcPortrait
  extend ActiveSupport::Concern
  include AttachedMedia

  included do
    has_one_attached :npc_portrait

    normalizes :npc_name, with: -> { it.strip.presence }
    validates :npc_name, length: { maximum: 40 }
    validates_attached_media :npc_portrait, types: ShopItem::IMAGE_TYPES, max_bytes: 2.megabytes,
                             type_message: "must be an image (PNG, JPEG, GIF, WebP or AVIF)",
                             size_message: "must be smaller than %{mb}MB"
  end
end
