# frozen_string_literal: true

require "omniauth-oauth2"

module OmniAuth
  module Strategies
    # Slack's v2 OAuth asks for user scopes under `user_scope`, and with no bot scope the token response has no
    # top-level `access_token`: the user token sits under `authed_user`, which the stock exchange cannot read.
    class Slack < OmniAuth::Strategies::OAuth2
      option :name, "slack"

      option :client_options, {
        site: "https://slack.com",
        authorize_url: "/oauth/v2/authorize",
        token_url: "/api/oauth.v2.access",
        auth_scheme: :request_body
      }

      option :authorize_params, { user_scope: "users.profile:write" }

      uid { authed_user["id"].to_s }

      info { { scope: authed_user["scope"] } }

      def build_access_token
        response = client.request(:post, client.token_url, body: {
          client_id: client.id, client_secret: client.secret, code: request.params["code"],
          redirect_uri: callback_url
        })
        body = response.parsed
        raise ::OAuth2::Error, response unless body.is_a?(Hash) && body["ok"]

        ::OAuth2::AccessToken.new(client, body.dig("authed_user", "access_token"), authed_user: body["authed_user"])
      end

      def authed_user = access_token.params[:authed_user] || access_token.params["authed_user"] || {}

      def callback_url
        options[:redirect_uri] || (full_host + callback_path)
      end
    end
  end
end

OmniAuth.config.add_camelization "slack", "Slack"
