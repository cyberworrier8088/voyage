# frozen_string_literal: true

class SlackDropPostJob < SlackApiJob
  def perform(drop_id)
    drop = SlackDrop.find_by(id: drop_id)
    return if drop.nil? || drop.message_ts.present?

    text = drop.text.presence || drop.announcement
    drop.update!(text: text)
    ts = Slack::Client.new.post_message(channel: drop.channel_id, thread_ts: drop.thread_ts,
                                        text: text, blocks: drop.blocks(text))
    drop.update!(message_ts: ts)
  end
end
