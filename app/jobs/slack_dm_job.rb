# frozen_string_literal: true

class SlackDmJob < ApplicationJob
  queue_as :default

  retry_on Slack::Client::Error, attempts: 4, wait: :polynomially_longer do |job, error|
    Rails.logger.warn("[slack] gave up on #{job.arguments.first[:category]}: #{error.message}")
  end

  RATE_LIMIT_ATTEMPTS = 5

  rescue_from Slack::Client::RateLimited do |error|
    if executions >= RATE_LIMIT_ATTEMPTS
      Rails.logger.warn("[slack] still rate limited after #{executions} tries, " \
                        "dropped #{arguments.first[:category]}")
    else
      retry_job wait: error.retry_after.seconds
    end
  end

  discard_on Slack::Client::NotConfigured do |job, _error|
    Rails.logger.info("[slack] not configured, skipped #{job.arguments.first[:category]}")
  end

  discard_on ActiveJob::DeserializationError, ActiveRecord::RecordNotFound

  # `path` and the rest of `**` are from jobs enqueued before notices rendered their own blocks.
  def perform(user_id:, category:, text:, blocks: nil, path: nil, username: nil, icon_url: nil, **)
    user = User.find_by(id: user_id)
    return if user.blank?

    # Re-check: the user may have muted this category while it sat in the queue.
    return unless Notice.wanted?(user, category)

    channel = Slack::Directory.slack_id_for(user)
    if channel.blank?
      Rails.logger.info("[slack] no channel for user #{user.id}, skipped #{category}")
      return
    end

    text = "#{text}\n\n#{ApplicationController.helpers.slack_url(path)}" if blocks.nil? && path.present?

    client = Slack::Client.new
    # A custom username posted to a bare user ID goes to the member's Slackbot DM, not the app's.
    channel = open_dm(client, channel) if username.present?
    client.post_message(channel: channel, text: text, blocks: blocks, username: username, icon_url: icon_url)
  rescue Slack::Client::Refused => e
    raise unless Slack::Client::UNREACHABLE.include?(e.code)

    Rails.logger.info("[slack] unreachable (#{e.code}), skipped #{category} for #{user_id}")
  end

  private

  # Without im:write the message still goes out, just to the Slackbot DM.
  def open_dm(client, slack_id)
    client.open_dm(slack_id)
  rescue Slack::Client::Refused => e
    raise unless e.code == "missing_scope"

    Rails.logger.warn("[slack] conversations.open needs im:write, posting to #{slack_id} directly")
    slack_id
  end
end
