# frozen_string_literal: true

require "test_helper"

class SlackChannelJoinTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    Setting.current.update!(launch_stage: "live")
    @channels = Rails.application.config.slack.join_channel_ids
    Rails.application.config.slack.join_channel_ids = %w[C1 C2]
  end

  teardown { Rails.application.config.slack.join_channel_ids = @channels }

  test "a new member is invited to every join channel once their Slack account is linked" do
    invites = []
    stub_request(:post, slack_url("conversations.invite")).to_return do |request|
      invites << JSON.parse(request.body)
      code = invites.size == 2 ? { ok: false, error: "already_in_channel" } : { ok: true }
      { status: 200, body: code.to_json, headers: { "Content-Type" => "application/json" } }
    end

    with_slack_token do
      OmniAuth.config.mock_auth[:hack_club] = hack_club_auth_hash(uid: "ident!joiner", email: "joiner@example.com",
                                                                  slack_id: "U0JOINER")
      perform_enqueued_jobs(only: SlackChannelJoinJob) { get "/auth/hack_club/callback" }

      assert_equal [ %w[C1 U0JOINER], %w[C2 U0JOINER] ], invites.map { [ it["channel"], it["users"] ] }

      perform_enqueued_jobs(only: SlackChannelJoinJob) { User.find_by!(slack_id: "U0JOINER").touch }
      assert_equal 2, invites.size
    end
    File.write(Rails.root.join("tmp/screenshots/slack_channel_join.json"), invites.to_json)
  end
end
