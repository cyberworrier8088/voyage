# frozen_string_literal: true

require "omniauth-oauth2"

module OmniAuth
  module Strategies
    # Hackatime has no OIDC discovery and no id_token, so it gets a hand-rolled strategy, not the OIDC one.
    class Hackatime < OmniAuth::Strategies::OAuth2
      option :name, "hackatime"

      option :client_options, {
        site: "https://hackatime.hackclub.com",
        authorize_url: "/oauth/authorize",
        token_url: "/oauth/token"
      }

      option :scope, "profile read"
      option :pkce, true

      uid { raw_info["id"].to_s }

      info do
        {
          email: primary_email,
          slack_id: raw_info["slack_id"],
          github_username: raw_info["github_username"],
          trust_factor: raw_info["trust_factor"]
        }
      end

      extra { { raw_info: raw_info } }

      def raw_info
        @raw_info ||= access_token.get("/api/v1/authenticated/me").parsed || {}
      rescue ::OAuth2::Error
        # A token that works for the exchange but not for /me still gets us a usable connection.
        @raw_info = {}
      end

      def primary_email
        raw_info["email"].presence || Array(raw_info["emails"]).first
      end

      # OmniAuth's default reconstruction breaks behind a proxy and fails Doorkeeper's exact-match check.
      def callback_url
        options[:redirect_uri] || (full_host + callback_path)
      end
    end
  end
end

OmniAuth.config.add_camelization "hackatime", "Hackatime"
