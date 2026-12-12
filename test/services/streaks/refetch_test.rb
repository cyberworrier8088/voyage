# frozen_string_literal: true

require "test_helper"

module Streaks
  class RefetchTest < ActiveSupport::TestCase
    setup do
      Setting.current.update!(default_hackatime_start_on: nil)
      @user = connected_user
      @user.update!(hackatime_start_on: @user.today - 30)
      create_project(user: @user, hackatime_names: %w[boat])
    end

    def stub_stats(seconds, status: 200)
      stub_request(:get, %r{/api/v1/users/#{@user.hackatime_user_id}/stats})
        .with { |request| request.uri.query_values.values_at("filter_by_project", "start_date") in [ "boat", /T/ ] }
        .to_return(status: status, body: { total_seconds: seconds }.to_json,
                   headers: { "Content-Type" => "application/json" })
    end

    test "inflated days in the window are overwritten with project time" do
      (0..2).each { ActivityDay.record!(user: @user, on: @user.today - it, seconds: 5.hours.to_i) }
      ActivityDay.record!(user: @user, on: @user.today - 1, source: :act)
      stub_stats(0)

      Refetch.call(@user, days: 14)

      assert_equal [ 0 ], @user.activity_days.pluck(:seconds).uniq
      assert_equal 0, @user.reload.streak_days
    end

    test "days outside the window and freeze days are left alone" do
      old = ActivityDay.record!(user: @user, on: @user.today - 20, seconds: 5.hours.to_i)
      frozen = ActivityDay.record!(user: @user, on: @user.today - 3, source: :frozen)
      stub_stats(0)

      Refetch.call(@user, days: 14)

      assert_equal 5.hours.to_i, old.reload.seconds
      assert frozen.reload.day_frozen?
    end

    test "a member with no linked projects is zeroed without asking Hackatime" do
      @user.projects.each { it.hackatime_links.delete_all }
      ActivityDay.record!(user: @user, on: @user.today - 1, seconds: 5.hours.to_i)
      hours = stub_hackatime_hours(5.hours.to_i)

      Refetch.call(@user, days: 14)

      assert_equal 0, @user.activity_days.find_by(on: @user.today - 1).seconds
      assert_not_requested hours
    end

    test "a Hackatime failure leaves the member's days as they were" do
      ActivityDay.record!(user: @user, on: @user.today - 1, seconds: 5.hours.to_i)
      stub_stats(0, status: 500)

      assert_not Refetch.call(@user, days: 14)
      assert_equal 5.hours.to_i, @user.activity_days.find_by(on: @user.today - 1).seconds
    end
  end
end
