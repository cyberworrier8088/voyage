# frozen_string_literal: true

require "test_helper"

class VisitTrackingTest < ActionDispatch::IntegrationTest
  test "a signed-in member records one visit day per local day" do
    user = create_user(time_zone: "America/Los_Angeles")

    travel_to Time.utc(2026, 10, 6, 18) do
      sign_in_as(user)
      get root_path
      get root_path
    end
    assert_equal [ Date.new(2026, 10, 6) ], user.visit_days.pluck(:on)

    # 06:00 UTC on the 7th is still the 6th in Los Angeles.
    travel_to(Time.utc(2026, 10, 7, 6)) { get root_path }
    assert_equal 1, user.visit_days.count

    travel_to(Time.utc(2026, 10, 7, 18)) { get root_path }
    assert_equal [ Date.new(2026, 10, 6), Date.new(2026, 10, 7) ], user.visit_days.order(:on).pluck(:on)
  end

  test "signed-out requests record nothing" do
    get root_path
    assert_equal 0, VisitDay.count
  end

  test "backfill turns past activity into visit days and can be re-run" do
    user = create_user
    travel_to(Time.utc(2026, 9, 1, 12)) { create_project(user: user) }
    user.update_columns(created_at: Time.utc(2026, 8, 30, 12), time_zone: "Not/AZone")

    VisitDay.backfill!
    VisitDay.backfill!

    assert_equal [ Date.new(2026, 8, 30), Date.new(2026, 9, 1) ], user.visit_days.order(:on).pluck(:on)
  end
end
