# frozen_string_literal: true

class SlackJoinRetryJob < SlackApiJob
  LOOKUP_EVERY = 12.hours

  def perform
    User.where.not(slack_id: nil).where.not(slack_join_refused_at: nil).find_each.with_index do |user, index|
      SlackChannelJoinJob.set(wait: SlackChannelJoinJob::BACKFILL_SPACING * index).perform_later(user_id: user.id)
    end

    # Saving a newly found Slack id enqueues SlackChannelJoinJob through the User callback.
    User.where(slack_id: nil).where.not(email: [ nil, "" ])
        .where("slack_checked_at IS NULL OR slack_checked_at < ?", LOOKUP_EVERY.ago)
        .find_each do |user|
      Slack::Directory.refresh!(user)
    rescue ActiveRecord::RecordInvalid => e
      Rails.logger.warn("[slack] couldn't save the lookup for user #{user.id}: #{e.message}")
    end
  end
end
