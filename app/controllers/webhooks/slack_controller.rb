# frozen_string_literal: true

module Webhooks
  # Slack's Events API and interactivity requests, verified by the signing secret.
  class SlackController < ActionController::Base
    include Throttling

    MAX_AGE = 5.minutes

    skip_forgery_protection

    throttle to: 600, within: 1.minute, with: -> { head :too_many_requests }

    before_action :verify_signature!

    def events
      return render(plain: params[:challenge]) if params[:type] == "url_verification"

      event = params[:event]&.to_unsafe_h
      receive(event) if params[:type] == "event_callback" && event.present? && drops_channel?(event["channel"])
      head :ok
    end

    def interactions
      payload = JSON.parse(params.require(:payload))
      action = Array(payload["actions"]).find { |a| a["action_id"] == SlackDrop::CLAIM_ACTION }
      drop = action && SlackDrop.find_by(id: action["value"])
      return head(:ok) if payload["type"] != "block_actions" || drop.nil?

      slack_id = payload.dig("user", "id")
      refusal = drop.claim(slack_id)
      if refusal
        blocks = Slack::Blocks.render("slack_drops/refusal", refusal: refusal)
        SlackEphemeralJob.perform_later(channel: drop.channel_id, user: slack_id, text: Slack::Blocks.fallback(blocks),
                                        blocks: blocks, thread_ts: drop.thread_ts)
      end
      head :ok
    rescue JSON::ParserError
      head :bad_request
    end

    private

    def receive(event)
      message = event["subtype"] == "message_changed" ? event["message"] : event

      if message&.dig("room").present?
        SlackHuddle.observe!(channel_id: event["channel"], thread_ts: message["ts"], room: message["room"],
                             joined_at: joined_at(event))
      elsif SlackDrop.counts?(event) && !SlackDrop.repeated?(event) && !SlackDrop.over_user_rate?(event) &&
            SlackDrop.count_message!
        SlackDrop.drop_for_messages!
      end

      SlackHuddle.enqueue_overdue_drops
    end

    # Only the huddle's opening message knows when its first participants joined.
    def joined_at(event)
      started = event.dig("room", "date_start").to_i
      event["subtype"] == "huddle_thread" && started.positive? ? Time.zone.at(started) : Time.current
    end

    def drops_channel?(channel)
      SlackDrop.enabled? && channel.present? && channel == SlackDrop.channel_id
    end

    def verify_signature!
      secret = Rails.application.config.slack.signing_secret
      timestamp = request.headers["X-Slack-Request-Timestamp"].to_s
      signature = request.headers["X-Slack-Signature"].to_s
      return head(:unauthorized) if secret.blank? || timestamp.blank? || signature.blank?
      return head(:unauthorized) if (Time.current.to_i - timestamp.to_i).abs > MAX_AGE.to_i

      expected = "v0=#{OpenSSL::HMAC.hexdigest('SHA256', secret, "v0:#{timestamp}:#{request.raw_post}")}"
      head :unauthorized unless ActiveSupport::SecurityUtils.secure_compare(expected, signature)
    end
  end
end
