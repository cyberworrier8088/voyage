# frozen_string_literal: true

require "net/http"

# Fetches the Slack avatar and stores it locally so nothing else fetches a
# remote URL directly — ImageMagick renders the share card from this file,
# and a renderer pointed at an arbitrary URL is an SSRF vector.
class FetchAvatarJob < ApplicationJob
  queue_as :default

  # Allowlist: Slack's avatar CDN, Slack's own domain, and Gravatar (for
  # accounts with no uploaded avatar). Anything else is refused, not followed.
  HOSTS = [ /\Aavatars\.slack-edge\.com\z/, /\A[a-z0-9.-]+\.slack\.com\z/,
            /\Asecure\.gravatar\.com\z/ ].freeze

  # Covers Slack's 512px PNG; read in chunks and aborted once exceeded so a
  # malicious/wrong URL can't fill the disk.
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
    # Never surfaced to the user — the page falls back to a placeholder silhouette.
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

  # No redirect following — a 3xx here would be a way around the host allowlist.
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
