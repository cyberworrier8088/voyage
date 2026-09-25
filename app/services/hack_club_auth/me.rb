# frozen_string_literal: true

module HackClubAuth
  # The address's own name and the legal name are only served here, not in the OIDC claims.
  module Me
    extend HttpJsonClient

    def self.fetch(token)
      return nil if token.blank?

      response = build_json_connection(url: Rails.application.config.hack_club_auth.base_url, token: token)
                   .get("/api/v1/me")
      identity = response.body["identity"] if response.success? && response.body.is_a?(Hash)
      identity if identity.is_a?(Hash)
    rescue Faraday::Error => e
      Rails.logger.warn("Hack Club Auth /api/v1/me failed: #{e.class}: #{e.message}")
      nil
    end
  end
end
