# frozen_string_literal: true

require "test_helper"

class HackatimeNudgeTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  test "the home page asks an unlinked member to connect, and stops once they have" do
    user = create_user(name: "Tiso")
    create_project(user: user)
    sign_in_as(user)

    get overview_path

    assert_select ".next-step form[action=?] button", "/auth/hackatime?back=1", text: "Connect Hackatime"
    assert_select "#home-book-page-home .quests__task--lit[href=?] .quests__name", profile_settings_path,
                  text: "Connect Hackatime"
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/hackatime_nudge.html"), response.body)

    linked = connected_user(name: "Myla")
    sign_in_as(linked)
    get overview_path

    assert_select ".next-step", text: /Connect Hackatime/, count: 0
    assert_select ".quests__name", text: "Connect Hackatime", count: 0
  end

  test "the Slack reminder goes once, at 17:00 their time, two days after signup" do
    fresh = travel_to(3.days.ago) { create_user(time_zone: "Asia/Tokyo") }
    travel_to(1.day.ago) { create_user(time_zone: "Asia/Tokyo") }
    travel_to(20.days.ago) { create_user(time_zone: "Asia/Tokyo") }
    travel_to(3.days.ago) { connected_user(time_zone: "Asia/Tokyo") }

    travel_to(Time.current.in_time_zone("Asia/Tokyo").change(hour: 11)) do
      assert_equal [], reminders_from { HackatimeNudgeJob.perform_now }
    end

    travel_to(Time.current.in_time_zone("Asia/Tokyo").change(hour: 17, min: 20)) do
      assert_equal [ fresh.id ], reminders_from { HackatimeNudgeJob.perform_now }
      assert_equal [], reminders_from { HackatimeNudgeJob.perform_now }
    end
  end

  test "the Slack reminder asks for Lapse too" do
    user = travel_to(3.days.ago) { create_user(time_zone: "Asia/Tokyo") }

    text = travel_to(Time.current.in_time_zone("Asia/Tokyo").change(hour: 17, min: 20)) do
      already = enqueued_jobs.size
      HackatimeNudgeJob.perform_now
      enqueued_jobs.drop(already).map { |job| job["arguments"].first }
                   .find { |args| args["user_id"] == user.id }["text"]
    end
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/hackatime_nudge.txt"), text)

    assert_includes text, "Hackatime"
    assert_includes text, "Lapse"
  end

  private

  def reminders_from
    already = enqueued_jobs.size
    yield
    enqueued_jobs.drop(already)
                 .select { |job| job["job_class"] == "SlackDmJob" && job["arguments"].first["category"] == "reminder" }
                 .map { |job| job["arguments"].first["user_id"] }
  end
end
