# frozen_string_literal: true

# One DM, sent off the request cycle.
#
# The same rule the app already applies to Hackatime: a page render never waits
# on somebody else's API. Enqueueing is a write this app controls; sending is a
# network call it does not.
#
# Everything here fails quietly. A notification that could not be sent is a log
# line, never an error a participant sees, because the participant did nothing
# wrong and there is nothing for them to do about it.
class SlackDmJob < ApplicationJob
  queue_as :default

  # A timeout, a 500, a blip. Worth a few tries on a widening gap and then not
  # worth any more: a badge notification landing forty minutes late is already
  # furniture.
  retry_on Slack::Client::Error, attempts: 4, wait: :polynomially_longer do |job, error|
    Rails.logger.warn("[slack] gave up on #{job.arguments.first[:category]}: #{error.message}")
  end

  # How many times a rate-limited DM is worth re-queueing before it is dropped.
  RATE_LIMIT_ATTEMPTS = 5

  # Slack said to wait, and it said for how long, so the wait is exactly that
  # rather than a guess at it.
  #
  # By hand rather than through `retry_on ..., wait: ->{}`, because ActiveJob
  # calls that lambda with the execution count and nothing else: the exception
  # carrying Slack's number is not in scope there, so the option cannot honour
  # it. `retry_job` can.
  #
  # Declared *after* the handler above even though it is the more specific of
  # the two. Rails searches rescue handlers bottom to top, so a handler
  # registered before its own superclass never runs.
  rescue_from Slack::Client::RateLimited do |error|
    if executions >= RATE_LIMIT_ATTEMPTS
      Rails.logger.warn("[slack] still rate limited after #{executions} tries, " \
                        "dropped #{arguments.first[:category]}")
    else
      retry_job wait: error.retry_after.seconds
    end
  end

  # No token at all. Retrying cannot fix a missing secret, and in production
  # this state cannot be reached without somebody having set SLACK_DISABLED on
  # purpose (see config/initializers/01_providers.rb).
  discard_on Slack::Client::NotConfigured do |job, _error|
    Rails.logger.info("[slack] not configured, skipped #{job.arguments.first[:category]}")
  end

  # The account went away between enqueue and run.
  discard_on ActiveJob::DeserializationError, ActiveRecord::RecordNotFound

  def perform(user_id:, category:, text:, path:)
    user = User.find_by(id: user_id)
    return if user.blank?

    # Checked again here, not only before enqueue. A participant who turns
    # notifications off while a job is queued has said something more recent
    # than the queue knows.
    return unless Notice.wanted?(user, category)

    channel = Slack::Directory.slack_id_for(user)
    if channel.blank?
      Rails.logger.info("[slack] no channel for user #{user.id}, skipped #{category}")
      return
    end

    Slack::Client.new.post_message(channel: channel, text: body(text, path))
  rescue Slack::Client::Refused => e
    # The workspace answered and said no. `users_not_found`, `cannot_dm_bot`
    # and friends are about this one person and will not come right on a
    # retry, so they die here rather than in `retry_on`.
    raise unless Slack::Client::UNREACHABLE.include?(e.code)

    Rails.logger.info("[slack] unreachable (#{e.code}), skipped #{category} for #{user_id}")
  end

  private

  # The link is part of the sentence rather than a bare URL on its own line,
  # so the DM reads as writing and the tap target says where it goes.
  def body(text, path)
    "#{text}\n<#{absolute(path)}|Open it in #{Keep::NAME}>"
  end

  # Absolute, always. A relative path in a Slack message is text.
  def absolute(path)
    return path if path.start_with?("http://", "https://")

    "#{Rails.application.config.app_url}#{path}"
  end
end
