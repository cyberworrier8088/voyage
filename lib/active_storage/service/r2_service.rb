require "active_storage/service/s3_service"

module ActiveStorage
  # S3Service#public_url builds a bucket URL; R2 serves public objects from a custom domain instead.
  class Service::R2Service < Service::S3Service
    def initialize(public_url:, **options)
      @public_base_url = public_url.chomp("/")
      super(**options, public: true)
    end

    private
      def public_url(key, **)
        "#{@public_base_url}/#{key}"
      end
  end
end
