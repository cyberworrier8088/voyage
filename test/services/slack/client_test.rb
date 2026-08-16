# frozen_string_literal: true

require "test_helper"

module Slack
  class ClientTest < ActiveSupport::TestCase
    setup { Rails.application.config.slack.token = "xoxb-test" }
    teardown { Rails.application.config.slack.token = nil }

    test "refuses to build without a token" do
      Rails.application.config.slack.token = nil

      assert_raises(Client::NotConfigured) { Client.new }
    end

    test "sends the bot token as a bearer header" do
      stub = stub_request(:get, slack_url("users.lookupByEmail"))
             .with(query: hash_including({}), headers: { "Authorization" => "Bearer xoxb-test" })
             .to_return(status: 200, body: { ok: true, user: { id: "U1" } }.to_json,
                        headers: { "Content-Type" => "application/json" })

      Client.new.lookup_by_email("maker@example.com")

      assert_requested stub
    end

    test "reads the id out of a lookup" do
      stub_slack("users.lookupByEmail", ok: true, user: { id: "U123" })

      assert_equal "U123", Client.new.lookup_by_email("maker@example.com")
    end

    test "does not call out at all for a blank email" do
      assert_nil Client.new.lookup_by_email("")
    end

    # The whole reason `call` cannot trust the HTTP status: this is a 200.
    test "an unreachable person is nil rather than an exception" do
      stub_slack("users.lookupByEmail", ok: false, error: "users_not_found")

      assert_nil Client.new.lookup_by_email("stranger@example.com")
    end

    test "a broken token still raises" do
      stub_slack("users.lookupByEmail", ok: false, error: "invalid_auth")

      error = assert_raises(Client::Refused) { Client.new.lookup_by_email("maker@example.com") }
      assert_equal "invalid_auth", error.code
    end

    test "prefers the display name over the old-style handle" do
      stub_slack("users.info",
                 ok: true,
                 user: { id: "U1", name: "old_handle", tz: "Europe/London",
                         profile: { display_name: "chosen" } })

      profile = Client.new.info("U1")

      assert_equal "chosen", profile.handle
      assert_equal "Europe/London", profile.time_zone
    end

    test "falls back to the old-style handle when the display name is blank" do
      stub_slack("users.info", ok: true, user: { id: "U1", name: "old_handle", profile: { display_name: "" } })

      assert_equal "old_handle", Client.new.info("U1").handle
    end

    test "info is nil for somebody who is not there" do
      stub_slack("users.info", ok: false, error: "user_not_found")

      assert_nil Client.new.info("U1")
    end

    test "a rate limit carries the workspace's own retry-after" do
      stub_slack("chat.postMessage", { ok: false, error: "ratelimited" },
                 status: 429, headers: { "Retry-After" => "17" })

      error = assert_raises(Client::RateLimited) do
        Client.new.post_message(channel: "U1", text: "hello")
      end
      assert_equal 17, error.retry_after
    end

    test "a rate limit with no header still waits" do
      stub_slack("chat.postMessage", { ok: false, error: "ratelimited" }, status: 429)

      error = assert_raises(Client::RateLimited) do
        Client.new.post_message(channel: "U1", text: "hello")
      end
      assert_operator error.retry_after, :>=, 1
    end

    test "posts to the user id as the channel and asks for no unfurling" do
      stub = stub_request(:post, slack_url("chat.postMessage"))
             .with { |request|
               body = JSON.parse(request.body)
               body["channel"] == "U1" && body["text"] == "hello" &&
                 body["unfurl_links"] == false && body["unfurl_media"] == false
             }
             .to_return(status: 200, body: { ok: true, ts: "1.2" }.to_json,
                        headers: { "Content-Type" => "application/json" })

      assert_equal "1.2", Client.new.post_message(channel: "U1", text: "hello")
      assert_requested stub
    end

    test "a transport failure becomes a Slack error" do
      stub_request(:get, slack_url("users.info")).with(query: hash_including({})).to_timeout

      assert_raises(Client::Error) { Client.new.info("U1") }
    end

    test "a response that is not an object is an error rather than a nil dig" do
      stub_request(:get, slack_url("users.info"))
        .with(query: hash_including({}))
        .to_return(status: 200, body: "[]", headers: { "Content-Type" => "application/json" })

      assert_raises(Client::Error) { Client.new.info("U1") }
    end
  end
end
