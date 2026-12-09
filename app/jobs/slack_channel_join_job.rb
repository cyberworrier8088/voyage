# frozen_string_literal: true

class SlackChannelJoinJob < SlackApiJob
  discard_on ActiveRecord::RecordNotFound

  def perform(user_id:)
    user = User.find(user_id)
    return if user.slack_id.blank?

    client = Slack::Client.new
    Rails.application.config.slack.join_channel_ids.each do |channel|
      client.invite(channel: channel, user: user.slack_id)
    rescue Slack::Client::Refused => e
      next if e.code == "already_in_channel"

      Rails.logger.warn("[slack] couldn't invite user #{user.id} to #{channel}: #{e.code}")
    end
  end
end
