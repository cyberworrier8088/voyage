require "active_storage/service/s3_service"

module ActiveStorage
  # S3Service#public_url builds a bucket URL; R2 serves public objects from a custom domain instead.
  class Service::R2Service < Service::S3Service
    def initialize(public_url:, **options)
      @public_base_url = public_url.chomp("/")
      super(**options, public: true)
    end

    private
      # The key has no file extension, so the fragment is the only part of the URL that tells
      # still_frames.js the image is a GIF.
      def public_url(key, content_type: nil, **)
        url = "#{@public_base_url}/#{key}"
        content_type == "image/gif" ? "#{url}#.gif" : url
      end

      # S3Service#stream checks existence once; a file deleted after that check raises a raw SDK error,
      # NotFound from the size lookup or NoSuchKey from the read.
      def stream(key, &)
        super
      rescue Aws::S3::Errors::NoSuchKey, Aws::S3::Errors::NotFound
        raise ActiveStorage::FileNotFoundError
      end
  end
end
