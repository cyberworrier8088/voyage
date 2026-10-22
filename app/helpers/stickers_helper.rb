# frozen_string_literal: true

module StickersHelper
  def sticker_images
    Dir[Rails.root.join("app/assets/images/landing/stickers/*.{png,webp}")].sort.map do |path|
      "landing/stickers/#{File.basename(path)}"
    end
  end
end
