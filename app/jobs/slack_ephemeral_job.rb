# frozen_string_literal: true

class SlackEphemeralJob < SlackApiJob
  def perform(channel:, user:, text:, thread_ts: nil)
    Slack::Client.new.post_ephemeral(channel: channel, user: user, text: text, thread_ts: thread_ts)
  end
end
