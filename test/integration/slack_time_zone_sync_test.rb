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

  def sign_in_and_refresh(user)
    with_slack_token do
      perform_enqueued_jobs(only: [ SlackProfileRefreshJob, StreaksRefetchJob ]) { sign_in_as(user) }
    end
  end

  test "signing in after changing zone in Slack moves today to the new zone" do
    travel_to Time.utc(2026, 12, 22, 21) do
      user = linked_member
      user.activity_days.create!(on: Date.new(2026, 12, 22), seconds: 3600)
      slack_answers(tz: "America/New_York")
      assert_equal 0, user.seconds_today

      sign_in_and_refresh(user)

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

    sign_in_and_refresh(user)

    assert_equal "Asia/Tehran", user.reload.time_zone
    assert_in_delta Time.current, user.slack_checked_at, 1.minute
  end

  # Ways the refetch could go wrong: old totals stay on the wrong day, a day dated ahead of the new zone keeps
  # its time, an earned streak day is lost, a member with no linked projects is zeroed, or a timeout ends it.
  def coder_with_days(days, names: %w[boat])
    connected_user(slack_id: "U0ZONE", time_zone: "Asia/Tehran", slack_checked_at: 2.days.ago,
                   hackatime_start_on: Date.new(2026, 12, 15)).tap do |user|
      create_project(user: user, hackatime_names: names)
      days.each { |day, seconds| user.activity_days.create!(on: Date.new(2026, 12, day), seconds: seconds) }
    end
  end

  def hackatime_answers(by_new_york_day)
    stub_request(:get, %r{/api/v1/users/[^/]+/stats}).to_return do |request|
      day = Time.iso8601(request.uri.query_values.fetch("start_date")).in_time_zone("America/New_York").day
      { status: 200, body: { total_seconds: by_new_york_day.fetch(day, 0) }.to_json,
        headers: { "Content-Type" => "application/json" } }
    end
  end

  def seconds_by_day(user) = user.activity_days.reload.to_h { |day| [ day.on.day, day.seconds ] }

  test "a zone change moves recorded time to the right days" do
    travel_to Time.utc(2026, 12, 22, 21) do
      user = coder_with_days({ 20 => 0, 21 => 2929, 22 => 19_999, 23 => 3000 })
      slack_answers(tz: "America/New_York")
      hackatime_answers({ 20 => 1606, 21 => 8811, 22 => 12_391 })

      sign_in_and_refresh(user)

      assert_equal({ 20 => 1606, 21 => 8811, 22 => 12_391, 23 => 0 }, seconds_by_day(user))
      assert_equal 3, user.reload.streak_days
      get streak_today_path
      assert_match "3h 26m 31s tracked today", response.body.squish

      File.write(Rails.root.join("tmp/screenshots/slack_time_zone_refetch.html"), response.body)
    end
  end

  test "a zone change keeps streak days that were already earned" do
    travel_to Time.utc(2026, 12, 22, 21) do
      user = coder_with_days({ 21 => 2000, 22 => 2000 })
      slack_answers(tz: "America/New_York")
      hackatime_answers({ 22 => 4000 })

      sign_in_and_refresh(user)

      assert_equal({ 21 => Setting.current.streak_threshold_seconds, 22 => 4000 }, seconds_by_day(user))
      assert_equal 2, user.reload.streak_days
    end
  end

  test "a zone change leaves recorded days alone when no Hackatime project is linked" do
    travel_to Time.utc(2026, 12, 22, 21) do
      user = coder_with_days({ 21 => 2000 }, names: [])
      slack_answers(tz: "America/New_York")

      sign_in_and_refresh(user)

      assert_equal "America/New_York", user.reload.time_zone
      assert_equal({ 21 => 2000 }, seconds_by_day(user))
    end
  end

  test "the refetch is tried again when Hackatime fails" do
    travel_to Time.utc(2026, 12, 22, 21) do
      user = coder_with_days({ 21 => 2000 })
      stub_request(:get, %r{/api/v1/users/[^/]+/stats}).to_timeout

      assert_enqueued_with(job: StreaksRefetchJob, args: [ user.id ]) { StreaksRefetchJob.perform_now(user.id) }
      assert_equal({ 21 => 2000 }, seconds_by_day(user))
    end
  end
end
