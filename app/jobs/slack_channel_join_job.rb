# frozen_string_literal: true

class SlackChannelJoinJob < SlackApiJob
  discard_on ActiveRecord::RecordNotFound

  # conversations.invite allows about 50 calls a minute; each job makes one call per join channel.
  BACKFILL_SPACING = 5.seconds

  # Refusals about the channel itself. Recording them would have the daily retry re-invite every member.
  CHANNEL_REFUSALS = %w[channel_not_found not_in_channel is_archived].freeze

  def perform(user_id:)
    user = User.find(user_id)
    return if user.slack_id.blank?

    client = Slack::Client.new
    refused = Rails.application.config.slack.join_channel_ids.count do |channel|
      client.invite(channel: channel, user: user.slack_id)
      false
    rescue Slack::Client::Refused => e
      next false if e.code == "already_in_channel"

      Rails.logger.warn("[slack] couldn't invite user #{user.id} to #{channel}: #{e.code}")
      CHANNEL_REFUSALS.exclude?(e.code)
    end

    user.update_columns(slack_join_refused_at: refused.zero? ? nil : Time.current)
  end
end
