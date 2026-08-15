# frozen_string_literal: true

module Slack
  # The three Slack Web API calls this app makes, and nothing else.
  #
  #   users.lookupByEmail   email  -> Slack id
  #   users.info            id     -> handle and timezone
  #   chat.postMessage      id     -> a DM
  #
  # Outbound only. There is no slash command, no Events API and no inbound
  # endpoint, so there is no request signature to verify and no public webhook
  # on the threat surface. Adding one later is a decision, not a default.
  #
  # Three calls is thin enough for Faraday directly rather than a gem, and it
  # is the same shape as Hackatime::Client, so there is one HTTP idiom in the
  # app rather than two.
  class Client
    class Error < StandardError; end

    # The workspace answered, and the answer was no. Carries Slack's own error
    # string, because the difference between `users_not_found` and
    # `invalid_auth` is the difference between "this participant is not in the
    # workspace" and "the whole bot is broken".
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

    # Slack errors that mean "this person, this time" rather than "the bot".
    # Every one of them is a participant we simply cannot reach: not in the
    # workspace, deactivated, or a bot account. None is worth a retry and none
    # is worth an exception a participant could ever see.
    UNREACHABLE = %w[
      users_not_found user_not_found user_not_visible account_inactive
      channel_not_found cannot_dm_bot is_bot not_in_channel
    ].freeze

    # Slack's own default when it rate limits without saying for how long.
    DEFAULT_RETRY_AFTER = 30

    def self.configured? = Rails.application.config.slack.token.present?

    def initialize(token: nil, base_url: nil)
      @token = token || Rails.application.config.slack.token
      raise NotConfigured, "no Slack bot token" if @token.blank?

      @base_url = base_url || Rails.application.config.slack.base_url
    end

    # The Slack id for an email address, or nil when that address is not in the
    # workspace. Nil rather than an exception: somebody signing up with a
    # personal address they do not use in Slack is an ordinary Tuesday, not a
    # fault.
    def lookup_by_email(email)
      return nil if email.blank?

      call(:get, "users.lookupByEmail", email: email).dig("user", "id")
    rescue Refused => e
      raise unless UNREACHABLE.include?(e.code)

      nil
    end

    # The profile, for the handle and the timezone. `users.info` carrying `tz`
    # is the reason this call is worth making at all: it settles the streak's
    # local-day boundary from the workspace rather than guessing from a
    # browser.
    # Biggest to smallest. Slack always sends the whole set or none of it, but
    # the fallbacks cost nothing and a missing key must not be an exception.
    AVATAR_SIZES = %w[image_512 image_192 image_72 image_48].freeze

    Profile = Data.define(:id, :handle, :time_zone, :avatar_url)

    def info(slack_id)
      user = call(:get, "users.info", user: slack_id)["user"] || {}

      Profile.new(
        id: user["id"],
        # `name` is the old-style handle and is always present. `display_name`
        # is what somebody chose to be called and is very often blank, so it
        # cannot be the only source.
        handle: user.dig("profile", "display_name").presence || user["name"].presence,
        time_zone: user["tz"].presence,
        # Largest first. Slack serves several sizes and the card draws at 176
        # square, so 512 is the smallest one that is not upscaled. Every size
        # is optional: a workspace account that never set a picture has none,
        # and the caller falls back to the silhouette.
        avatar_url: AVATAR_SIZES.filter_map { |key| user.dig("profile", key).presence }.first
      )
    rescue Refused => e
      raise unless UNREACHABLE.include?(e.code)

      nil
    end

    # One DM. `channel` takes a user id directly and Slack opens the
    # conversation itself, so there is no `conversations.open` round trip.
    #
    # `text` is the fallback and the notification preview, so it is never
    # empty even when blocks carry the real layout. A DM that pushes to a phone
    # as "This content can't be displayed" is worse than no DM.
    def post_message(channel:, text:, blocks: nil)
      body = { channel: channel, text: text }
      body[:blocks] = blocks if blocks.present?
      # The bot never wants a preview card for its own deep links: the message
      # already says what the link is, and an unfurl doubles the height of
      # every notification in the program.
      body[:unfurl_links] = false
      body[:unfurl_media] = false

      call(:post, "chat.postMessage", **body)["ts"]
    end

    private

    def call(verb, method, **params)
      response = verb == :get ? connection.get(method, params) : connection.post(method, params)
      body = response.body

      # Slack answers 429 with a body that is not the ok/error envelope, so the
      # status has to be checked before the envelope is trusted.
      raise RateLimited, retry_after(response) if response.status == 429

      unless body.is_a?(Hash)
        raise Error, "Slack returned #{body.class} from #{method}, expected an object"
      end

      # Slack answers 200 with `ok: false` for everything from a missing user
      # to a revoked token. The HTTP status is not the result.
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
        # No `raise_error`, unlike Hackatime::Client. Slack puts the outcome in
        # the body and uses 200 for failures, so raising on status would catch
        # only the rate limit and miss every real error.
        f.headers["Authorization"] = "Bearer #{@token}"
        f.headers["Accept"] = "application/json"
        f.options.timeout = 10
        f.options.open_timeout = 5
      end
    end
  end
end
