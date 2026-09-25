# frozen_string_literal: true

class SlackApiJob < ApplicationJob
  queue_as :default

  retry_on Slack::Client::Error, attempts: 4, wait: :polynomially_longer

  rescue_from Slack::Client::RateLimited do |error|
    retry_job wait: error.retry_after.seconds if executions < 5
  end

  discard_on Slack::Client::NotConfigured, ActiveJob::DeserializationError
end
