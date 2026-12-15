# frozen_string_literal: true

# URL paths of the bundled WebP files that animate. A WebP URL does not show whether the file animates,
# so still_frames.js reads this list to know which images to freeze.
module AnimatedImages
  ASSETS = Rails.root.join("app/assets/images")
  PUBLIC = Rails.public_path
  # In the VP8X chunk's flags byte.
  ANIMATION_FLAG = 0x02

  class << self
    def paths
      @paths ||= (asset_paths + public_paths).sort.freeze
    end

    def animated?(file)
      header = File.binread(file, 21)
      header&.bytesize == 21 && header[8, 8] == "WEBPVP8X" && header.getbyte(20).anybits?(ANIMATION_FLAG)
    end

    private

    def asset_paths
      ASSETS.glob("**/*.webp").select { |file| animated?(file) }.map do |file|
        URI(ActionController::Base.helpers.image_path(file.relative_path_from(ASSETS).to_s)).path
      end
    end

    # public/assets holds the precompiled copies of the files above.
    def public_paths
      PUBLIC.glob("**/*.webp").reject { |file| file.relative_path_from(PUBLIC).to_s.start_with?("assets/") }
            .select { |file| animated?(file) }.map { |file| "/#{file.relative_path_from(PUBLIC)}" }
    end
  end
end
