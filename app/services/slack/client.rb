# frozen_string_literal: true

module Slack
  # The three Slack Web API calls this app makes, and nothing else:
  # `users.lookupByEmail`, `users.info` and `chat.postMessage`.
  #
  # Outbound only. No slash command, no Events API and no inbound endpoint, so
  # there is no request signature to verify and no public webhook on the threat
  # surface. Adding one later is a decision, not a default.
  class Client
    class Error < StandardError; end

    # Carries Slack's own error string: `users_not_found` and `invalid_auth`
    # are the difference between one missing participant and a broken bot.
    class Refused < Error
      attr_reader :code

      def initialize(code, method)
        @code = code.to_s
        super("Slack refused #{method}: #{@code}")
      end
    end

    class RateLimited < Error
      attr_reader :retry_after

      def initialize(retry_after)
        @retry_after = retry_after
        super("Slack rate limited this request, retry in #{retry_after}s")
      end
    end

    class NotConfigured < Error; end

    # Errors that mean "this person" rather than "the bot". None is worth a
    # retry, and none should ever surface to a participant.
    UNREACHABLE = %w[
      users_not_found user_not_found user_not_visible account_inactive
      channel_not_found cannot_dm_bot is_bot not_in_channel
    ].freeze

    DEFAULT_RETRY_AFTER = 30

    def self.configured? = Rails.application.config.slack.token.present?

    def initialize(token: nil, base_url: nil)
      @token = token || Rails.application.config.slack.token
      raise NotConfigured, "no Slack bot token" if @token.blank?

      @base_url = base_url || Rails.application.config.slack.base_url
    end

    # Nil rather than an exception: somebody signing up with an address they do
    # not use in Slack is ordinary, not a fault.
    def lookup_by_email(email)
      return nil if email.blank?

      call(:get, "users.lookupByEmail", email: email).dig("user", "id")
    rescue Refused => e
      raise unless UNREACHABLE.include?(e.code)

      nil
    end

    # `users.info` carrying `tz` is why this call is worth making: it settles
    # the streak's local-day boundary rather than guessing from a browser.
    #
    # Biggest to smallest, and every size is optional: an account that never set
    # a picture has none, and the caller falls back to the silhouette.
    AVATAR_SIZES = %w[image_512 image_192 image_72 image_48].freeze

    Profile = Data.define(:id, :handle, :time_zone, :avatar_url)

    def info(slack_id)
      user = call(:get, "users.info", user: slack_id)["user"] || {}

      Profile.new(
        id: user["id"],
        # `display_name` is what somebody chose and is very often blank, so
        # `name`, the old-style handle, is the fallback.
        handle: user.dig("profile", "display_name").presence || user["name"].presence,
        time_zone: user["tz"].presence,
        avatar_url: AVATAR_SIZES.filter_map { |key| user.dig("profile", key).presence }.first
      )
    rescue Refused => e
      raise unless UNREACHABLE.include?(e.code)

      nil
    end

    # `channel` takes a user id directly, so there is no `conversations.open`
    # round trip. `text` is the notification preview and is never empty, even
    # when blocks carry the layout: a push reading "This content can't be
    # displayed" is worse than no DM.
    def post_message(channel:, text:, blocks: nil)
      body = { channel: channel, text: text }
      body[:blocks] = blocks if blocks.present?
      # No preview cards for our own deep links: an unfurl doubles the height
      # of every notification in the program.
      body[:unfurl_links] = false
      body[:unfurl_media] = false

      call(:post, "chat.postMessage", **body)["ts"]
    end

    private

    def call(verb, method, **params)
      response = verb == :get ? connection.get(method, params) : connection.post(method, params)
      body = response.body

      # 429 comes back without the ok/error envelope, so the status is checked
      # before the body is trusted.
      raise RateLimited, retry_after(response) if response.status == 429

      unless body.is_a?(Hash)
        raise Error, "Slack returned #{body.class} from #{method}, expected an object"
      end

      # Slack answers 200 with `ok: false` for everything from a missing user
      # to a revoked token.
      raise Refused.new(body["error"], method) unless body["ok"]

      body
    rescue Faraday::Error => e
      raise Error, "Slack request to #{method} failed: #{e.message}"
    end

    def retry_after(response)
      response.headers["retry-after"].to_i.clamp(1, 300)
    rescue StandardError
      DEFAULT_RETRY_AFTER
    end

    def connection
      @connection ||= Faraday.new(url: @base_url) do |f|
        f.request :json
        f.response :json
        # No `raise_error`: Slack uses 200 for failures, so raising on status
        # would catch the rate limit and miss every real error.
        f.headers["Authorization"] = "Bearer #{@token}"
        f.headers["Accept"] = "application/json"
        f.options.timeout = 10
        f.options.open_timeout = 5
      end
    end
  end
end
