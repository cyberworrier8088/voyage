# frozen_string_literal: true

require "test_helper"

class LoopsSyncCheckJobTest < ActiveSupport::TestCase
  setup do
    config = Rails.application.config
    config.airtable.pat = "pat-test"
    config.airtable.base_id = "appTest"
    config.slack.token = "xoxb-test"
    config.slack.sync_check_email = "voyage-alerts-abc@hackclub.enterprise.slack.com"
    config.slack.sync_check_channel = "C0ALERTS"
    @ping = stub_request(:patch, airtable_records_url(Airtable::Schema.users_table))
            .to_return(status: 200, body: { records: [] }.to_json, headers: { "Content-Type" => "application/json" })
    @alert = stub_request(:post, slack_url("chat.postMessage"))
             .to_return(status: 200, body: { ok: true, ts: "1" }.to_json, headers: { "Content-Type" => "application/json" })
  end

  teardown do
    config = Rails.application.config
    config.airtable.pat = config.airtable.base_id = config.slack.token = nil
    config.slack.sync_check_email = config.slack.sync_check_channel = nil
  end

  def channel_has(*messages)
    stub_request(:get, /conversations\.history/)
      .to_return(status: 200, body: { ok: true, messages: messages }.to_json,
                 headers: { "Content-Type" => "application/json" })
  end

  test "a recent test email means no alert, and the next test email is sent" do
    channel_has({ "files" => [ { "filetype" => "email" } ] })

    LoopsSyncCheckJob.perform_now

    assert_not_requested @alert
    assert_requested(:patch, airtable_records_url(Airtable::Schema.users_table)) do |request|
      fields = JSON.parse(request.body)["records"].first["fields"]
      fields["User ID"] == "sync-check" && fields[Airtable::Schema.loops_column("voyageSyncCheck")].present?
    end
  end

  test "no test email for two hours posts one alert, and an alert already in the channel stops a second" do
    channel_has

    LoopsSyncCheckJob.perform_now
    assert_requested(:post, slack_url("chat.postMessage")) { |request| JSON.parse(request.body)["text"] == LoopsSyncCheckJob::ALERT }

    channel_has({ "text" => LoopsSyncCheckJob::ALERT })
    LoopsSyncCheckJob.perform_now
    assert_requested @alert, times: 1
  end

  test "it does nothing until the channel and its email address are set" do
    Rails.application.config.slack.sync_check_channel = nil

    LoopsSyncCheckJob.perform_now

    assert_not_requested @ping
    assert_not_requested @alert
  end
end
