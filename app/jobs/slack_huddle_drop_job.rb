# frozen_string_literal: true

# Enqueued for each huddle's `next_drop_at`. Jobs can be lost on restart, so channel events also enqueue overdue huddles; duplicates lose the compare-and-set below.
class SlackHuddleDropJob < SlackApiJob
  def perform(huddle_id)
    huddle = SlackHuddle.find_by(id: huddle_id)
    return if huddle.nil? || huddle.ended? || !SlackDrop.enabled?

    due = huddle.next_drop_at
    return if due.nil? || due > Time.current

    following = SlackHuddle.next_drop_at
    return unless SlackHuddle.where(id: huddle.id, next_drop_at: due).update_all(next_drop_at: following) == 1

    huddle.reload
    begin
      huddle.refresh!
    rescue Slack::Client::Error => e
      Rails.logger.warn("[slack] huddle #{huddle.id} refresh failed, using stored state: #{e.message}")
    end
    return if huddle.ended?

    SlackDrop.drop_in_huddle!(huddle) if huddle.drop_eligible?
    huddle.schedule_drop
  end
end
