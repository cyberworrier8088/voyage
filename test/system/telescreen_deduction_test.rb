# frozen_string_literal: true

require "application_system_test_case"

class TelescreenDeductionTest < ApplicationSystemTestCase
  test "an admin approves a proposed hours deduction from the review page" do
    project = create_shipped_project(repo_url: "https://example.com/repo")
    admin = create_user(admin: true)
    record_ship_hours(project, seconds: 10 * 3600)
    project.approve!(reviewer: admin, message: "Good.", justification: nil,
                     hours: project.next_hour_review(reviewer: admin))
    project.store_integrity!(passed: true, trust_score: 6, deflate_seconds: 4 * 3600)
    project.apply_integrity!(passed: true)

    sign_in_as admin
    page.current_window.resize_to(1440, 900)
    visit review_project_path(project)
    assert_text "Fraud review proposed removing 4.0 hours."
    assert_field "Approved hours", with: "6.0"
    screenshot "review-page/hours-deduction"

    accept_confirm { click_on "Approve", match: :first, exact: true }
    assert_text "Deduction approved. Payout released."
    assert project.reload.reward_released?
    assert_equal 6.0, project.approved_hours
  end
end
