# frozen_string_literal: true

# One DM, sent off the request cycle: a page render never waits on somebody
# else's API. Everything here fails quietly, because a notification that could
# not be sent is nothing the participant can do anything about.
class SlackDmJob < ApplicationJob
  queue_as :default

  # Worth a few tries and then not: a badge notification landing forty minutes
  # late is already furniture.
  retry_on Slack::Client::Error, attempts: 4, wait: :polynomially_longer do |job, error|
    Rails.logger.warn("[slack] gave up on #{job.arguments.first[:category]}: #{error.message}")
  end

  RATE_LIMIT_ATTEMPTS = 5

  # Slack says how long to wait, so the wait is exactly that. By hand rather
  # than `retry_on ..., wait: ->{}`, because ActiveJob calls that lambda with
  # the execution count alone and the exception is not in scope.
  #
  # Declared *after* the handler above despite being more specific: Rails
  # searches rescue handlers bottom to top.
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

    # Checked again: somebody who muted a category while this sat in the queue
    # has said something more recent than the queue knows.
    return unless Notice.wanted?(user, category)

    channel = Slack::Directory.slack_id_for(user)
    if channel.blank?
      Rails.logger.info("[slack] no channel for user #{user.id}, skipped #{category}")
      return
    end

    Slack::Client.new.post_message(channel: channel, text: body(text, path))
  rescue Slack::Client::Refused => e
    # About this one person and not fixable by a retry, so it dies here rather
    # than in `retry_on`.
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
