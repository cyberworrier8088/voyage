# frozen_string_literal: true

require "test_helper"

class StreakTest < ActiveSupport::TestCase
  setup do
    @user = create_user
    # No window, so a test can put a day anywhere without fighting the
    # counting start date. The window itself is tested at the bottom.
    Setting.current.update!(default_hackatime_start_on: nil)
  end

  def worked(days_ago, seconds: 2.hours.to_i)
    ActivityDay.record!(user: @user, on: @user.today - days_ago, seconds: seconds)
  end

  def recount = Streaks::Recount.call(@user)

  # --- Binary, never proportional ------------------------------------------

  test "ten hours is worth exactly what fifteen minutes is worth" do
    long = create_user
    short = create_user
    ActivityDay.record!(user: long, on: long.today, seconds: 10.hours.to_i)
    ActivityDay.record!(user: short, on: short.today, seconds: 16.minutes.to_i)

    assert_equal Streaks::Recount.call(long), Streaks::Recount.call(short)
  end

  test "a day under the threshold does not count" do
    worked(0, seconds: 5.minutes.to_i)

    assert_equal 0, recount
  end

  test "lowering the threshold re-qualifies days that already happened" do
    worked(0, seconds: 5.minutes.to_i)
    worked(1, seconds: 5.minutes.to_i)

    assert_equal 0, recount

    Setting.current.update!(streak_threshold_seconds: 60)

    assert_equal 2, recount, "the seconds were kept, so the days come back"
  end

  # --- The run -------------------------------------------------------------

  test "consecutive days run" do
    3.times { |n| worked(n) }

    assert_equal 3, recount
  end

  test "a quiet today does not break a run" do
    (1..3).each { |n| worked(n) }

    assert_equal 3, recount, "the day is not over yet"
  end

  test "a gap ends the run once the freezes are gone" do
    worked(0)
    worked(1)
    worked(5)

    assert_equal 2, recount
  end

  test "the longest run is kept after the current one ends" do
    (1..4).each { |n| worked(n) }

    assert_equal 4, recount

    @user.activity_days.destroy_all
    worked(0)

    assert_equal 1, recount
    assert_equal 4, @user.reload.longest_streak_days
  end

  # --- Freezes -------------------------------------------------------------

  test "a freeze accrues per week and is capped at two" do
    (0..30).each { |n| worked(n) }
    recount

    assert_equal Streaks::Recount::MAX_FREEZES, @user.reload.streak_freezes
  end

  test "a freeze is spent automatically on a missed day" do
    (0..13).each { |n| worked(n) unless n == 3 }
    before = @user.streak_freezes

    assert_equal 14, recount, "the missed day is bridged, not skipped"
    assert @user.reload.streak_freezes < Streaks::Recount::MAX_FREEZES + before
    assert ActivityDay.find_by(user: @user, on: @user.today - 3).day_frozen?,
           "the spend has to be a row somebody can point at"
  end

  test "spending a freeze is recorded once, however often this runs" do
    (0..13).each { |n| worked(n) unless n == 3 }

    3.times { recount }

    assert_equal 1, @user.activity_days.day_frozen.count
    assert_equal 14, @user.reload.streak_days
  end

  # The walk off the end of somebody's first week must not spend both freezes
  # covering days before they signed up.
  test "a freeze is never spent on a gap with nothing behind it" do
    (0..13).each { |n| worked(n) }
    recount
    @user.reload

    assert_equal 14, @user.streak_days
    assert_equal 0, @user.activity_days.day_frozen.count
  end

  test "a run cannot be bought outright with freezes" do
    (0..20).each { |n| worked(n) if n.even? }
    recount

    assert_operator @user.reload.streak_days, :<=, 5,
                    "two freezes bridge two gaps, not every other day forever"
  end

  # --- Acts ----------------------------------------------------------------

  test "shipping qualifies the day, so a phone does not break a run" do
    project = create_project(user: @user)
    project.ship!(actor: @user)

    day = ActivityDay.find_by(user: @user, on: @user.today)

    assert day.day_act?
    assert_equal 1, @user.reload.streak_days
  end

  test "a reviewer's verdict does not qualify the participant's day" do
    project = create_shipped_project(user: @user)
    @user.activity_days.destroy_all
    project.approve!(reviewer: create_reviewer, message: "Good.", justification: nil)

    assert_equal 0, @user.activity_days.count,
                 "being reviewed is not the participant turning up"
  end

  test "an act never downgrades a tracked day" do
    worked(0, seconds: 4.hours.to_i)
    create_project(user: @user)

    day = ActivityDay.find_by(user: @user, on: @user.today)

    assert day.day_act?
    assert_equal 4.hours.to_i, day.seconds, "the tracked reading is kept"
  end

  # --- The window ----------------------------------------------------------

  test "a run never reaches back past the counting start date" do
    (0..9).each { |n| worked(n) }
    @user.update!(hackatime_start_on: @user.today - 4)

    assert_equal 5, recount
  end

  # --- Days ----------------------------------------------------------------

  test "a day is the participant's own, not the server's" do
    @user.update!(time_zone: "Pacific/Kiritimati")
    other = create_user(time_zone: "Pacific/Niue")

    # Kiritimati is UTC+14 and Niue is UTC-11, twenty-five hours apart, so for
    # one hour in every twenty-four they are two calendar days apart. Pinned to
    # an instant inside that hour rather than left to the clock: this used to
    # assert the gap was never more than a day, which was true for twenty-three
    # hours out of every twenty-four and a red suite for the other one.
    travel_to Time.utc(2026, 6, 1, 10, 30) do
      assert_equal 2, (@user.today - other.today).to_i
    end

    assert_equal "UTC", create_user.time_zone_or_default
  end

  test "the recount is idempotent" do
    (0..5).each { |n| worked(n) }

    assert_equal recount, recount
    assert_equal 6, @user.reload.streak_days
  end
end
