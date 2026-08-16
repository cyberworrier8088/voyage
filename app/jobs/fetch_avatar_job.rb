# frozen_string_literal: true

require "net/http"

# Pulls the Slack profile picture down and stores it, so everything that draws
# a face reads a local file.
#
# A job because it is somebody else's server: a page render never waits on one.
# Stored rather than hotlinked because the share card is drawn by ImageMagick,
# and a renderer pointed at a URL is a renderer somebody can point somewhere
# else. This way the only thing that ever fetches a remote address is this
# file, under the rules below.
class FetchAvatarJob < ApplicationJob
  queue_as :default

  # The only hosts this will fetch from. Slack serves avatars off its own CDN
  # and off Gravatar for accounts that never uploaded one. Anything else is
  # either a redirect somewhere unexpected or a URL that did not come from
  # `users.info`, and both are refused rather than followed.
  HOSTS = [ /\Aavatars\.slack-edge\.com\z/, /\A[a-z0-9.-]+\.slack\.com\z/,
            /\Asecure\.gravatar\.com\z/ ].freeze

  # Enough for the 512px PNG Slack serves, and small enough that a wrong URL
  # cannot fill the disk. The body is read in chunks and abandoned the moment
  # it goes over, rather than being measured after it has all arrived.
  MAX_BYTES = 3.megabytes

  TYPES = %w[image/png image/jpeg image/gif image/webp].freeze

  OPEN_TIMEOUT = 5
  READ_TIMEOUT = 10

  discard_on ActiveJob::DeserializationError, ActiveRecord::RecordNotFound

  def perform(user_id:)
    user = User.find_by(id: user_id)
    return if user.blank? || user.avatar_url.blank?

    body, type = fetch(user.avatar_url)
    return if body.blank?

    user.avatar.attach(io: StringIO.new(body), filename: "#{user.id}-avatar#{extension(type)}",
                       content_type: type)
  rescue Error => e
    # A face nobody can fetch is a silhouette, which is what the page draws
    # without one. Never an error a participant sees.
    Rails.logger.warn("[avatar] user #{user_id}: #{e.message}")
  end

  private

  class Error < StandardError; end

  def fetch(raw)
    uri = URI.parse(raw)
    raise Error, "not https: #{raw}" unless uri.is_a?(URI::HTTPS)
    raise Error, "host not allowed: #{uri.host}" unless HOSTS.any? { |rule| rule.match?(uri.host) }

    read(uri)
  rescue URI::InvalidURIError => e
    raise Error, "unparseable: #{e.message}"
  end

  # No redirect following. Slack hands out the address of the file itself, so a
  # 3xx here means the URL is not what it claimed to be, and chasing it is how
  # a host allowlist gets walked around.
  def read(uri)
    Net::HTTP.start(uri.host, uri.port, use_ssl: true,
                    open_timeout: OPEN_TIMEOUT, read_timeout: READ_TIMEOUT) do |http|
      http.request(Net::HTTP::Get.new(uri)) do |response|
        raise Error, "HTTP #{response.code}" unless response.is_a?(Net::HTTPOK)

        type = response.content_type.to_s.split(";").first.to_s.strip
        raise Error, "not an image: #{type.presence || 'no content type'}" unless TYPES.include?(type)

        return [ body_within_limit(response), type ]
      end
    end
  rescue Net::OpenTimeout, Net::ReadTimeout, SocketError, OpenSSL::SSL::SSLError, SystemCallError => e
    raise Error, "#{e.class}: #{e.message}"
  end

  def body_within_limit(response)
    body = +""
    response.read_body do |chunk|
      body << chunk
      raise Error, "over #{MAX_BYTES} bytes" if body.bytesize > MAX_BYTES
    end
    body
  end

  def extension(type) = { "image/jpeg" => ".jpg", "image/gif" => ".gif", "image/webp" => ".webp" }
    .fetch(type, ".png")
end
