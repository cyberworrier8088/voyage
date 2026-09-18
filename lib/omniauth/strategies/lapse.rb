# frozen_string_literal: true

require "omniauth-oauth2"

module OmniAuth
  module Strategies
    # Lapse's OAuth has no discovery document and no id_token, and every API response is wrapped in an
    # `{ ok:, data: }` envelope, so it gets a hand-rolled strategy like Hackatime's.
    class Lapse < OmniAuth::Strategies::OAuth2
      option :name, "lapse"

      option :client_options, {
        site: "https://api.lapse.hackclub.com",
        authorize_url: "/api/auth/authorize",
        token_url: "/api/auth/token",
        auth_scheme: :request_body
      }

      option :scope, "user:read timelapse:read"
      option :pkce, true

      uid { raw_info["id"].to_s }

      info do
        {
          handle: raw_info["handle"],
          name: raw_info["displayName"],
          image: raw_info["profilePictureUrl"],
          hackatime_id: raw_info["hackatimeId"],
          slack_id: raw_info["slackId"]
        }
      end

      extra { { raw_info: raw_info } }

      # Lapse never exposes an email; identity here is the Lapse id plus the Hackatime id it was signed up with.
      def raw_info
        @raw_info ||= begin
          body = access_token.get("/api/user/myself").parsed
          body.is_a?(Hash) && body["ok"] ? body.dig("data", "user") || {} : {}
        end
      rescue ::OAuth2::Error
        @raw_info = {}
      end

      def callback_url
        options[:redirect_uri] || (full_host + callback_path)
      end
    end
  end
end

OmniAuth.config.add_camelization "lapse", "Lapse"
