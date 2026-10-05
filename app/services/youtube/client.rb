# frozen_string_literal: true

module Youtube
  class Client
    class Error < StandardError; end

    TIMEOUT = 10
    OPEN_TIMEOUT = 5

    WATCH_URL = "https://www.youtube.com/watch"

    def initialize(api_key: Rails.application.config.youtube.api_key, base_url: Rails.application.config.youtube.base_url)
      @api_key = api_key
      @base_url = base_url
    end

    # "public" or "unlisted"; nil for a private or deleted video.
    def privacy_status(video_id)
      @api_key.present? ? api_privacy_status(video_id) : page_privacy_status(video_id)
    end

    private

    def api_privacy_status(video_id)
      response = connection.get("videos", part: "status", id: video_id, key: @api_key)
      raise Error, "YouTube answered #{response.status}" unless response.success?

      Array(response.body["items"]).first&.dig("status", "privacyStatus")
    rescue Faraday::Error => e
      # The message can contain the request URL, which carries the key.
      raise Error, "YouTube request failed (#{e.class.name.demodulize})"
    end

    # A private video and YouTube's bot check both answer LOGIN_REQUIRED with no isUnlisted, so only
    # ERROR (removed) counts as an answer; anything else raises so a page change never blocks shipping.
    def page_privacy_status(video_id)
      response = Faraday.new do |f|
        f.headers["Accept-Language"] = "en-US"
        f.options.timeout = TIMEOUT
        f.options.open_timeout = OPEN_TIMEOUT
      end.get(WATCH_URL, v: video_id)
      raise Error, "YouTube answered #{response.status}" unless response.success?

      case response.body
      when /"isUnlisted":true/ then "unlisted"
      when /"isUnlisted":false/ then "public"
      when /"playabilityStatus":\{"status":"ERROR"/ then nil
      else raise Error, "YouTube's video page didn't say whether the video is public"
      end
    rescue Faraday::Error => e
      raise Error, "YouTube request failed (#{e.class.name.demodulize})"
    end

    def connection
      @connection ||= Faraday.new(url: "#{@base_url}/") do |f|
        f.response :json
        f.headers["Accept"] = "application/json"
        f.options.timeout = TIMEOUT
        f.options.open_timeout = OPEN_TIMEOUT
      end
    end
  end
end
