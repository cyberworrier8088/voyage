# frozen_string_literal: true

require "test_helper"

module Streaks
  class BackfillTest < ActiveSupport::TestCase
    setup do
      @user = connected_user
      Setting.current.update!(default_hackatime_start_on: nil)
    end

    # One request per day, and the day is the query. Everything here is about
    # not making that request more than once.
    def stub_day(date, seconds)
      stub_hackatime_hours(seconds, query: hash_including(
        "start_date" => date.iso8601, "end_date" => date.iso8601
      ))
    end

    test "a day is fetched once and never asked about again" do
      @user.update!(created_at: 2.days.ago, hackatime_start_on: @user.today - 1)
      yesterday = stub_day(@user.today - 1, 3.hours.to_i)
      stub_day(@user.today, 3.hours.to_i)

      Backfill.call(@user)
      Backfill.call(@user)

      assert_requested yesterday, times: 1, at_least_times: nil
    end

    # The only day still moving.
    test "today is refetched every run" do
      @user.update!(hackatime_start_on: @user.today)
      today = stub_day(@user.today, 1.hour.to_i)

      2.times { Backfill.call(@user) }

      assert_requested today, times: 2
    end

    test "a quiet day is recorded at zero rather than asked about forever" do
      @user.update!(hackatime_start_on: @user.today - 1)
      stub_day(@user.today - 1, 0)
      stub_day(@user.today, 0)

      Backfill.call(@user)
      day = ActivityDay.find_by(user: @user, on: @user.today - 1)

      assert_not_nil day
      assert_equal 0, day.seconds
      assert_not day.qualified?
    end

    # The days that decide the current streak land first; the history behind
    # them fills in over the next few runs.
    test "the first run is capped and works backwards from today" do
      @user.update!(hackatime_start_on: @user.today - 20)
      stub_hackatime_hours(2.hours.to_i)

      result = Backfill.call(@user, limit: 3)

      assert_equal 3, result.days_fetched
      assert_equal [ @user.today - 2, @user.today - 1, @user.today ],
                   @user.activity_days.reload.pluck(:on)
      assert_equal 3, result.streak_days
    end

    test "nothing before the counting start date is ever fetched" do
      @user.update!(hackatime_start_on: @user.today)
      before = stub_day(@user.today - 1, 5.hours.to_i)
      stub_day(@user.today, 5.hours.to_i)

      Backfill.call(@user)

      assert_not_requested before
    end

    test "a dead token disconnects rather than failing the same way forever" do
      @user.update!(hackatime_start_on: @user.today)
      stub_request(:get, hackatime_url("/api/v1/authenticated/hours"))
        .with(query: hash_including({}))
        .to_return(status: 401)

      result = Backfill.call(@user)

      assert_not result.ok?
      assert_not @user.reload.hackatime_connected?
    end

    test "a partial history is kept when the API gives out halfway" do
      @user.update!(hackatime_start_on: @user.today - 3)
      stub_day(@user.today, 3.hours.to_i)
      stub_day(@user.today - 1, 3.hours.to_i)
      stub_request(:get, hackatime_url("/api/v1/authenticated/hours"))
        .with(query: hash_including("start_date" => (@user.today - 2).iso8601))
        .to_return(status: 500)

      result = Backfill.call(@user)

      assert_not result.ok?
      assert_equal 2, @user.activity_days.reload.count
      assert_equal 2, @user.reload.streak_days, "what landed still counts"
    end

    test "a user with no Hackatime is not a failure worth a request" do
      result = Backfill.call(create_user)

      assert_not result.ok?
      assert_equal 0, result.days_fetched
    end
  end
end
