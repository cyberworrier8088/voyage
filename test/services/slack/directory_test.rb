# frozen_string_literal: true

require "test_helper"

module Slack
  class DirectoryTest < ActiveSupport::TestCase
    setup { Rails.application.config.slack.token = "xoxb-test" }
    teardown { Rails.application.config.slack.token = nil }

    def found(id: "U1", tz: "Europe/London", handle: "maker")
      stub_slack("users.lookupByEmail", ok: true, user: { id: id })
      stub_slack("users.info", ok: true, user: { id: id, name: handle, tz: tz, profile: {} })
    end

    test "an id we already have costs no request at all" do
      user = create_user(slack_id: "U9")

      assert_equal "U9", Directory.slack_id_for(user)
      assert_not_requested :get, slack_url("users.lookupByEmail"), query: hash_including({})
    end

    test "looks the id up from the email and keeps it" do
      user = create_user
      found(id: "U7")

      assert_equal "U7", Directory.slack_id_for(user)
      assert_equal "U7", user.reload.slack_id
    end

    test "takes the timezone from Slack when the account has none" do
      user = create_user(time_zone: nil)
      found(tz: "America/New_York")

      Directory.refresh!(user)

      assert_equal "America/New_York", user.reload.time_zone
    end

    test "never overwrites a timezone the participant already set" do
      user = create_user(time_zone: "Asia/Tokyo")
      found(tz: "America/New_York")

      Directory.refresh!(user)

      assert_equal "Asia/Tokyo", user.reload.time_zone
    end

    test "a failed lookup is stamped so the next event does not try again" do
      user = create_user
      stub_slack("users.lookupByEmail", ok: false, error: "users_not_found")

      assert_nil Directory.slack_id_for(user)
      assert_not_nil user.reload.slack_checked_at
      assert_nil Directory.slack_id_for(user)
      assert_requested :get, slack_url("users.lookupByEmail"), query: hash_including({}), times: 1
    end

    test "a stamp older than the retry window is tried again" do
      user = create_user(slack_checked_at: (Directory::RETRY_AFTER + 1.hour).ago)
      found(id: "U4")

      assert_equal "U4", Directory.slack_id_for(user)
    end

    test "a broken token is a log line rather than an exception" do
      user = create_user
      stub_slack("users.lookupByEmail", ok: false, error: "invalid_auth")

      assert_nothing_raised { assert_nil Directory.slack_id_for(user) }
      assert_not_nil user.reload.slack_checked_at
    end

    test "a timeout raises without stamping, so the caller can retry" do
      user = create_user
      stub_request(:any, slack_url("users.lookupByEmail")).with(query: hash_including({})).to_timeout

      assert_raises(Client::Unavailable) { Directory.slack_id_for(user) }
      assert_nil user.reload.slack_checked_at
    end

    test "a rate limit raises without stamping" do
      user = create_user
      stub_slack("users.lookupByEmail", { ok: false, error: "ratelimited" }, status: 429, headers: { "Retry-After" => "7" })

      assert_raises(Client::RateLimited) { Directory.slack_id_for(user) }
      assert_nil user.reload.slack_checked_at
    end

    test "handle_for gives nil on a timeout" do
      user = create_user
      stub_request(:any, slack_url("users.lookupByEmail")).with(query: hash_including({})).to_timeout

      assert_nil Directory.handle_for(user)
    end

    test "nothing happens at all without a token" do
      Rails.application.config.slack.token = nil
      user = create_user

      assert_not Directory.refresh!(user)
      assert_nil user.reload.slack_checked_at
    end
  end
end
