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

  # Their evening, not the server's. The whole point of holding a timezone is
  # that a streak boundary is local.
  def in_their_evening(user, &block)
    travel_to(Time.current.in_time_zone(user.time_zone).change(hour: 20), &block)
  end

  # A run that is alive but has nothing on today yet, which is the only state
  # either streak message is about.
  def worked_yesterday
    user = create_user(time_zone: "Europe/London")
    ActivityDay.record!(user: user, on: user.today - 1, source: :act)
    Streaks::Recount.call(user)
    user
  end

  test "nobody without a run going is looked at" do
    create_user(streak_days: 0)

    assert_empty categories_from { StreakSweepJob.perform_now }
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

  test "nothing is sent while it is still the middle of somebody's day" do
    user = worked_yesterday

    travel_to(Time.current.in_time_zone(user.time_zone).change(hour: 11)) do
      assert_empty categories_from { StreakSweepJob.perform_now }
    end
  end

  test "somebody who already worked today is left alone" do
    user = worked_yesterday
    ActivityDay.record!(user: user, on: user.today, source: :act)

    in_their_evening(user) do
      assert_empty categories_from { StreakSweepJob.perform_now }
    end
  end

  # One bad row must not end the pass for everybody else on the list.
  test "a failure on one participant does not stop the others" do
    broken = create_user(streak_days: 2, time_zone: "Nowhere/Invented")
    fine = create_user(streak_days: 2, time_zone: "Europe/London")

    assert_nothing_raised { StreakSweepJob.perform_now }
    assert_equal 0, fine.reload.streak_days
    assert_equal 2, broken.reload.streak_days
  end
end
