# frozen_string_literal: true

# Sent off the request cycle; fails quietly since there's nothing the
# participant can do about a notification that couldn't be sent.
class SlackDmJob < ApplicationJob
  queue_as :default

  retry_on Slack::Client::Error, attempts: 4, wait: :polynomially_longer do |job, error|
    Rails.logger.warn("[slack] gave up on #{job.arguments.first[:category]}: #{error.message}")
  end

  RATE_LIMIT_ATTEMPTS = 5

  # Handled by hand, not `retry_on wait: ->{}`, since that lambda only gets
  # the execution count, not the exception (so no access to retry_after).
  # Declared after the handler above because Rails matches bottom to top.
  rescue_from Slack::Client::RateLimited do |error|
    if executions >= RATE_LIMIT_ATTEMPTS
      Rails.logger.warn("[slack] still rate limited after #{executions} tries, " \
                        "dropped #{arguments.first[:category]}")
    else
      retry_job wait: error.retry_after.seconds
    end
  end

  # Retrying cannot fix a missing secret.
  discard_on Slack::Client::NotConfigured do |job, _error|
    Rails.logger.info("[slack] not configured, skipped #{job.arguments.first[:category]}")
  end

  discard_on ActiveJob::DeserializationError, ActiveRecord::RecordNotFound

  def perform(user_id:, category:, text:, path:)
    user = User.find_by(id: user_id)
    return if user.blank?

    # Re-check: the user may have muted this category while it sat in the queue.
    return unless Notice.wanted?(user, category)

    channel = Slack::Directory.slack_id_for(user)
    if channel.blank?
      Rails.logger.info("[slack] no channel for user #{user.id}, skipped #{category}")
      return
    end

    Slack::Client.new.post_message(channel: channel, text: body(text, path))
  rescue Slack::Client::Refused => e
    # Per-user failure, not fixable by retry, so handled here rather than retry_on.
    raise unless Slack::Client::UNREACHABLE.include?(e.code)

    Rails.logger.info("[slack] unreachable (#{e.code}), skipped #{category} for #{user_id}")
  end

  private

  def body(text, path)
    "#{text}\n<#{absolute(path)}|Open it in #{Keep::NAME}>"
  end

  # A relative path in a Slack message is text, not a link.
  def absolute(path)
    return path if path.start_with?("http://", "https://")

    "#{Rails.application.config.app_url}#{path}"
  end
end
