# frozen_string_literal: true

require "application_system_test_case"

class AdminStatsSystemTest < ApplicationSystemTestCase
  test "an admin reads each stats tab and changes the filter" do
    today = Date.current
    12.times do |i|
      signup = today - (i * 4) - 2
      user = create_user(created_at: signup.to_time, experience_level: %w[beginner experienced unsure][i % 3])
      (0..((today - signup).to_i)).step(i.even? ? 2 : 9).each { |offset| VisitDay.create!(user: user, on: signup + offset) }
      create_project(user: user) if i % 2 == 0
    end
    sign_in_as(create_user(admin: true))

    visit admin_root_path
    click_on "Stats"
    assert_selector ".line-chart svg"
    screenshot "admin-stats-activity"

    { "Funnel" => ".bar-list", "Retention" => "table", "Churn" => ".line-chart", "Engagement" => ".stat" }.each do |tab, selector|
      click_on tab
      assert_selector "a.tab.is-current", text: tab
      assert_selector selector
      screenshot "admin-stats-#{tab.downcase}"
    end

    select "Beginner", from: "Members"
    select "Last 90 days", from: "Range"
    click_on "Show"
    assert_selector "a.tab.is-current", text: "Engagement"
    assert_equal "beginner", find_field("Members").value

    page.driver.browser.manage.window.resize_to(MobileViewport::WIDTH, MobileViewport::HEIGHT)
    click_on "Retention"
    screenshot "admin-stats-retention-mobile"
  end
end
