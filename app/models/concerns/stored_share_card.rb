# frozen_string_literal: true

# Draws the card once per digest and keeps it in Active Storage; the including
# model names its renderer and the stored filename.
module StoredShareCard
  extend ActiveSupport::Concern

  included do
    has_one_attached :share_card
  end

  def share_card!
    wanted = share_card_renderer.digest_for(self)
    return share_card if share_card.attached? && share_card_digest == wanted

    png = share_card_renderer.new(self).to_png

    with_lock do
      reload
      next share_card if share_card.attached? && share_card_digest == wanted

      share_card.attach(io: StringIO.new(png), filename: "#{share_card_filename}.png",
                        content_type: "image/png")
      update_column(:share_card_digest, wanted)
    end

    share_card
  end

  def share_card_png(card = share_card!)
    card.download
  rescue ActiveStorage::FileNotFoundError
    update_column(:share_card_digest, nil)
    share_card!.download
  end
end
