# frozen_string_literal: true

require "test_helper"

class SlackTimeZoneSyncTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup { Setting.current.update!(launch_stage: "live") }

  def linked_member
    create_user(slack_id: "U0ZONE", time_zone: "Asia/Tehran", slack_checked_at: 2.days.ago)
  end

  def slack_answers(**user)
    stub_slack("users.info", ok: true, user: { id: "U0ZONE", name: "maker", profile: {}, **user })
  end

  test "signing in after changing zone in Slack moves today to the new zone" do
    travel_to Time.utc(2026, 12, 22, 21) do
      user = linked_member
      user.activity_days.create!(on: Date.new(2026, 12, 22), seconds: 3600)
      slack_answers(tz: "America/New_York")
      assert_equal 0, user.seconds_today

      with_slack_token { perform_enqueued_jobs { sign_in_as(user) } }

      assert_equal "America/New_York", user.reload.time_zone
      get streak_today_path
      assert_response :success
      assert_match "1h tracked today", response.body.squish

      artifact = Rails.root.join("tmp/screenshots/slack_time_zone_sync.html")
      FileUtils.mkdir_p(artifact.dirname)
      File.write(artifact, response.body)
    end
  end

  test "the stored zone is kept when Slack gives none" do
    user = linked_member
    slack_answers

    with_slack_token { perform_enqueued_jobs { sign_in_as(user) } }

    assert_equal "Asia/Tehran", user.reload.time_zone
    assert_in_delta Time.current, user.slack_checked_at, 1.minute
  end
end
