# frozen_string_literal: true

module HackClubAuth
  # The address's own name and the legal name are only served here, not in the OIDC claims.
  module Me
    extend HttpJsonClient

    class Error < StandardError; end
    class Unauthorized < Error; end

    def self.fetch(token)
      return nil if token.blank?

      fetch!(token)
    rescue Error => e
      Rails.logger.warn("Hack Club Auth /api/v1/me failed: #{e.message}")
      nil
    end

    def self.fetch!(token)
      response = build_json_connection(url: Rails.application.config.hack_club_auth.base_url, token: token)
                   .get("/api/v1/me")
      raise Unauthorized, "token rejected" if response.status == 401
      raise Error, "status #{response.status}" unless response.success?

      identity = response.body["identity"] if response.body.is_a?(Hash)
      raise Error, "no identity in response" unless identity.is_a?(Hash)

      identity
    rescue Faraday::Error => e
      raise Error, "#{e.class}: #{e.message}"
    end
  end
end
