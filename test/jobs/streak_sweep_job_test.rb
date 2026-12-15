# frozen_string_literal: true

require "test_helper"

class StreakSweepJobTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  def categories_from
    already = enqueued_jobs.size
    yield
    enqueued_jobs.drop(already)
                 .select { |job| job["job_class"] == "SlackDmJob" }
                 .map { |job| job["arguments"].first["category"] }
  end

  def in_their_evening(user, &block)
    travel_to(Time.current.in_time_zone(user.time_zone).change(hour: 20), &block)
  end

  def worked_yesterday
    user = create_user(time_zone: "Europe/London")
    ActivityDay.record!(user: user, on: user.today - 1, seconds: 2.hours.to_i)
    Streaks::Recount.call(user)
    user
  end

  test "a run that has already lapsed is reported as ended" do
    user = create_user(streak_days: 3, time_zone: "Europe/London")

    in_their_evening(user) do
      assert_equal [ "streak" ], categories_from { StreakSweepJob.perform_now }
    end
    assert_equal 0, user.reload.streak_days
  end

  test "a day with nothing on it yet gets one nudge in the evening" do
    user = worked_yesterday

    in_their_evening(user) do
      assert_equal [ "streak" ], categories_from { StreakSweepJob.perform_now }
    end
  end

  test "later evening runs on the same day do not nudge again" do
    user = worked_yesterday
    evening = Time.current.in_time_zone(user.time_zone).change(hour: 19, min: 5)

    sent = (0..4).flat_map do |hour|
      travel_to(evening + hour.hours) { categories_from { StreakSweepJob.perform_now } }
    end

    assert_equal [ "streak" ], sent
    assert_equal 1, Notification.streak.where(user: user).count
  end

  test "hackatime time on a linked project is pulled at 18:00 local and starts a streak" do
    Setting.current.update!(default_hackatime_start_on: nil)
    stats = stub_hackatime_ai_seconds(2.hours.to_i)

    travel_to(Time.find_zone("Europe/London").now.change(hour: 18, min: 5)) do
      user = connected_user(time_zone: "Europe/London", hackatime_start_on: Date.current)
      create_project(user: user, hackatime_names: [ "boat" ])

      assert_empty categories_from { StreakSweepJob.perform_now }
      assert_equal 1, user.reload.streak_days
    end
    assert_requested stats, at_least_times: 1
    assert_requested :get, %r{/stats}, query: hash_including("filter_by_project" => "boat")
  end

  test "time outside Voyage projects does not start a streak" do
    Setting.current.update!(default_hackatime_start_on: nil)
    hours = stub_hackatime_hours(2.hours.to_i)
    stats = stub_hackatime_ai_seconds(2.hours.to_i)

    travel_to(Time.find_zone("Europe/London").now.change(hour: 18, min: 5)) do
      user = connected_user(time_zone: "Europe/London", hackatime_start_on: Date.current)

      StreakSweepJob.perform_now
      assert_equal 0, user.reload.streak_days
    end
    assert_not_requested hours
    assert_not_requested stats
  end

  test "time tracked after the 23:00 pull is fetched just after midnight" do
    Setting.current.update!(default_hackatime_start_on: nil)
    stats = stub_hackatime_ai_seconds(2.hours.to_i)
    noon = Time.find_zone("Europe/London").now.change(hour: 12)
    user = nil

    travel_to(noon) do
      user = connected_user(time_zone: "Europe/London", hackatime_start_on: Date.current - 1,
                            hackatime_token_expires_at: 2.days.from_now)
      create_project(user: user, hackatime_names: [ "boat" ])
      ActivityDay.record!(user: user, on: user.today - 1, seconds: 2.hours.to_i)
      ActivityDay.record!(user: user, on: user.today, seconds: 5.minutes.to_i)
      Streaks::Recount.call(user)
    end

    travel_to((noon + 1.day).change(hour: 0, min: 5)) do
      assert_empty categories_from { StreakSweepJob.perform_now }

      yesterday = user.activity_days.find_by!(on: user.today - 1)
      assert_equal 2.hours.to_i, yesterday.seconds
      assert yesterday.day_tracked?
    end
    assert_requested stats, at_least_times: 1
  end

  test "hackatime is not asked outside the sync hours" do
    hours = stub_hackatime_ai_seconds(2.hours.to_i)

    travel_to(Time.find_zone("Europe/London").now.change(hour: 11)) do
      connected_user(time_zone: "Europe/London")
      StreakSweepJob.perform_now
    end
    assert_not_requested hours
  end

  test "nothing is sent while it is still the middle of somebody's day" do
    user = worked_yesterday

    travel_to(Time.current.in_time_zone(user.time_zone).change(hour: 11)) do
      assert_empty categories_from { StreakSweepJob.perform_now }
    end
  end

  test "somebody who already worked today is left alone" do
    user = worked_yesterday
    ActivityDay.record!(user: user, on: user.today, seconds: 2.hours.to_i)

    in_their_evening(user) do
      assert_empty categories_from { StreakSweepJob.perform_now }
    end
  end

  test "a failure on one participant does not stop the others" do
    broken = create_user(streak_days: 2, time_zone: "Europe/London")
    fine = create_user(streak_days: 2, time_zone: "Europe/London")
    recount = Streaks::Recount.method(:call)
    Streaks::Recount.define_singleton_method(:call) do |user, **options|
      raise "recount failed" if user.id == broken.id
      recount.call(user, **options)
    end

    assert_nothing_raised { StreakSweepJob.perform_now }
    assert_equal 0, fine.reload.streak_days
    assert_equal 2, broken.reload.streak_days
  ensure
    Streaks::Recount.define_singleton_method(:call, recount) if recount
  end
end
