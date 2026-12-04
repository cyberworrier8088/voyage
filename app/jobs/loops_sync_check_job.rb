# frozen_string_literal: true

# Email Tools reports no failures back, so Voyage sends itself a test email through the same path every hour:
# Airtable row, Email Tools, a Loops workflow, then the Slack channel's email address. When none has arrived
# for a while, it posts an alert in that channel, at most once per OVERDUE window.
class LoopsSyncCheckJob < ApplicationJob
  queue_as :default

  PROPERTY = "voyageSyncCheck"
  ROW_ID = "sync-check"
  OVERDUE = 2.hours
  ALERT = "No test email from the Voyage sync check reached this channel in the last 2 hours, " \
          "so member emails might not be sending. Check the Email Tools sync and the \"Voyage sync check\" workflow in Loops."

  def perform
    email = Rails.application.config.slack.sync_check_email
    channel = Rails.application.config.slack.sync_check_channel
    return if email.blank? || channel.blank? || !Airtable::Client.configured? || !Slack::Client.configured?

    slack = Slack::Client.new
    alert(slack, channel) if overdue?(slack, channel)
    ping(email)
  end

  private

  def overdue?(slack, channel)
    messages = slack.history(channel: channel, oldest: OVERDUE.ago)
    messages.none? { |message| email?(message) || message["text"] == ALERT }
  end

  def email?(message) = Array(message["files"]).any? { |file| file["filetype"] == "email" }

  def alert(slack, channel)
    Rails.logger.warn("[loops] sync check overdue")
    slack.post_message(channel: channel, text: ALERT)
  end

  def ping(email)
    Airtable::Client.new.upsert(
      table: Airtable::Schema.users_table, merge_on: Airtable::Schema::USER_KEY,
      records: [ { Airtable::Schema::USER_KEY => ROW_ID, "Email" => email,
                   Airtable::Schema.loops_column(PROPERTY) => Time.current.utc.iso8601 } ]
    )
  end
end
