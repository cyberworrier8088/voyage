# frozen_string_literal: true

class SlackDropClaimedJob < SlackApiJob
  def perform(drop_id)
    drop = SlackDrop.includes(:claimed_by).find_by(id: drop_id)
    return if drop.nil? || !drop.claimed? || drop.message_ts.blank?

    client = Slack::Client.new
    client.update_message(channel: drop.channel_id, ts: drop.message_ts, text: drop.text,
                          blocks: drop.claimed_blocks(drop.text))
    client.post_message(channel: drop.channel_id, thread_ts: drop.thread_ts || drop.message_ts,
                        text: drop.congratulation(drop.claimed_by.slack_id))
  end
end
