# frozen_string_literal: true

require "test_helper"

module Streaks
  class BackfillTest < ActiveSupport::TestCase
    setup do
      @user = connected_user
      create_project(user: @user, hackatime_names: %w[boat])
      Setting.current.update!(default_hackatime_start_on: nil)
    end

    def stats_url = %r{\A#{Regexp.escape(hackatime_url("/api/v1/users/#{@user.hackatime_user_id}/stats"))}}

    def stub_stats(seconds, query: hash_including({}), status: 200)
      stub_request(:get, stats_url).with(query: query)
        .to_return(status: status, body: { total_seconds: seconds }.to_json,
                   headers: { "Content-Type" => "application/json" })
    end

    def local_day(date)
      start = Time.find_zone(@user.time_zone_or_default).local(date.year, date.month, date.day)
      [ start, start.end_of_day ]
    end

    def stub_day(date, seconds)
      stub_stats(seconds, query: hash_including(
        "start_date" => local_day(date).first.utc.iso8601, "end_date" => local_day(date).last.utc.iso8601,
        "filter_by_project" => "boat"
      ))
    end

    test "only time on the member's linked projects is asked for" do
      @user.update!(hackatime_start_on: @user.today)
      create_project(user: create_user, hackatime_names: %w[raft])
      deleted = create_project(user: @user, hackatime_names: %w[canoe])
      deleted.update_columns(deleted_at: Time.current)
      hours = stub_hackatime_hours(5.hours.to_i)
      today = stub_day(@user.today, 1.hour.to_i)

      Backfill.call(@user)

      assert_requested today, times: 1
      assert_not_requested hours
      assert_equal 1, @user.reload.streak_days
    end

    test "a member with no linked projects is never asked, so other time can't count" do
      @user.projects.each { it.hackatime_links.delete_all }
      @user.update!(hackatime_start_on: @user.today)
      hours = stub_hackatime_hours(5.hours.to_i)
      stats = stub_stats(5.hours.to_i)

      result = Backfill.call(@user)

      assert result.ok?
      assert_not_requested hours
      assert_not_requested stats
      assert_equal 0, @user.reload.streak_days
    end

    test "a day is fetched once and never asked about again" do
      @user.update!(created_at: 2.days.ago, hackatime_start_on: @user.today - 1)
      yesterday = stub_day(@user.today - 1, 3.hours.to_i)
      stub_day(@user.today, 3.hours.to_i)

      Backfill.call(@user)
      Backfill.call(@user)

      assert_requested yesterday, times: 1, at_least_times: nil
    end

    test "yesterday is fetched once more when it was last recorded before it ended" do
      @user.update!(hackatime_start_on: @user.today - 1)
      yesterday = @user.today - 1
      travel_to(Time.find_zone(@user.time_zone_or_default).local(yesterday.year, yesterday.month, yesterday.day, 12)) do
        ActivityDay.record!(user: @user, on: yesterday, seconds: 5.minutes.to_i)
      end
      full = stub_day(yesterday, 5.minutes.to_i)
      stub_day(@user.today, 0)

      2.times { Backfill.call(@user) }

      assert_requested full, times: 1
    end

    test "yesterday's late hours replace the part recorded before it ended" do
      @user.update!(hackatime_start_on: @user.today - 1)
      yesterday = @user.today - 1
      travel_to(Time.find_zone(@user.time_zone_or_default).local(yesterday.year, yesterday.month, yesterday.day, 12)) do
        ActivityDay.record!(user: @user, on: yesterday, seconds: 5.minutes.to_i)
      end
      stub_day(yesterday, 3.hours.to_i)
      stub_day(@user.today, 0)

      Backfill.call(@user)

      assert_equal 3.hours.to_i, @user.activity_days.find_by(on: yesterday).seconds
    end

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

    test "the first run is capped and works backwards from today" do
      @user.update!(hackatime_start_on: @user.today - 20)
      stub_stats(2.hours.to_i)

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
      stub_stats(0, status: 401)

      result = Backfill.call(@user)

      assert_not result.ok?
      assert_not @user.reload.hackatime_connected?
    end

    test "a partial history is kept when the API gives out halfway" do
      @user.update!(hackatime_start_on: @user.today - 3)
      stub_day(@user.today, 3.hours.to_i)
      stub_day(@user.today - 1, 3.hours.to_i)
      stub_stats(0, query: hash_including("start_date" => local_day(@user.today - 2).first.utc.iso8601), status: 500)

      result = Backfill.call(@user)

      assert_not result.ok?
      assert_equal 2, @user.activity_days.reload.count
      assert_equal 2, @user.reload.streak_days, "what landed still counts"
    end
  end
end
