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

  test "the backfill task invites members who linked Slack before the join channels existed, spaced out" do
    linked = %w[U0OLD1 U0OLD2].map { |id| create_user(slack_id: id).tap { clear_enqueued_jobs } }
    create_user(slack_id: nil)
    clear_enqueued_jobs
    Rails.application.load_tasks if Rake::Task.tasks.none? { it.name == "slack:invite_to_join_channels" }

    with_slack_token do
      assert_output(/queued invites for 2 members/) { Rake::Task["slack:invite_to_join_channels"].execute }
    end

    jobs = enqueued_jobs.select { it["job_class"] == "SlackChannelJoinJob" }
    assert_equal linked.map(&:id).sort, jobs.map { it["arguments"].first["user_id"] }.sort
    waits = jobs.map { Time.zone.parse(it["scheduled_at"].to_s).to_f }.sort
    assert_operator waits.last - waits.first, :>=, SlackChannelJoinJob::BACKFILL_SPACING.to_f
    File.write(Rails.root.join("tmp/screenshots/slack_channel_join_backfill.json"), jobs.to_json)
  end
end
