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

  def perform(user_id:, category:, text:, path:, title: nil, fields: {}, link_label: nil)
    user = User.find_by(id: user_id)
    return if user.blank?

    # Re-check: the user may have muted this category while it sat in the queue.
    return unless Notice.wanted?(user, category)

    channel = Slack::Directory.slack_id_for(user)
    if channel.blank?
      Rails.logger.info("[slack] no channel for user #{user.id}, skipped #{category}")
      return
    end

    url = absolute(path)
    text = absolute_links(text)
    link_label = link_label.presence || "Open it in #{Keep::NAME}"

    Slack::Client.new.post_message(channel: channel,
                                   text: fallback(title, text, url, link_label),
                                   blocks: blocks(title, text, fields, url, link_label))
  rescue Slack::Client::Refused => e
    raise unless Slack::Client::UNREACHABLE.include?(e.code)

    Rails.logger.info("[slack] unreachable (#{e.code}), skipped #{category} for #{user_id}")
  end

  private

  # Slack limits: header 150 chars, section text 3000, a field 2000, 10 fields, 50 blocks.
  def blocks(title, text, fields, url, link_label)
    blocks = []
    blocks << { type: "header", text: { type: "plain_text", text: title.truncate(150) } } if title.present?
    text.split(/\n{2,}/).compact_blank.first(45).each do |paragraph|
      blocks << { type: "section", text: { type: "mrkdwn", text: paragraph.truncate(3000) } }
    end
    if fields.present?
      blocks << { type: "section", fields: fields.first(10).map { |label, value|
        { type: "mrkdwn", text: "*#{label}*\n#{value}".truncate(2000) }
      } }
    end
    blocks << { type: "actions", elements: [
      { type: "button", text: { type: "plain_text", text: link_label.truncate(75) }, url: url }
    ] }
  end

  # Shown in push notifications and by clients that can't draw blocks.
  def fallback(title, text, url, link_label)
    [ title, text, "<#{url}|#{link_label}>" ].compact_blank.join("\n\n")
  end

  # Notices write in-app links as `<\/path|label>`; Slack needs them absolute.
  def absolute_links(text)
    text.gsub(%r{<(/[^|>]*)(\|[^>]*)?>}) { "<#{absolute(Regexp.last_match(1))}#{Regexp.last_match(2)}>" }
  end

  def absolute(path)
    return path if path.start_with?("http://", "https://")

    "#{Rails.application.config.app_url}#{path}"
  end
end
