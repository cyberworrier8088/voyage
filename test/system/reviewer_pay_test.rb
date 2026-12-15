# frozen_string_literal: true

require "application_system_test_case"

class ReviewerPaySystemTest < ApplicationSystemTestCase
  setup do
    @was_rate = ReviewPayout.spot_check_rate
    ReviewPayout.spot_check_rate = 0
  end

  teardown { ReviewPayout.spot_check_rate = @was_rate }

  test "a reviewer sees what they're owed and an admin marks it paid" do
    reviewer = create_reviewer
    admin = create_user(admin: true)
    approved = create_shipped_project(title: "Solder Station")
    record_ship_hours(approved, seconds: 25 * 3600)
    approved.approve!(reviewer: reviewer, message: "Nice.", justification: "Checked.",
                      hours: approved.next_hour_review(reviewer: reviewer))
    rejected = create_shipped_project(title: "Weather Bot")
    rejected.reject!(reviewer: reviewer, reason: "The demo link is broken.")
    ReviewPayout.find_by!(project: rejected).update!(spot_check: :pending)

    sign_in_as reviewer
    page.current_window.resize_to(1440, 900)
    visit review_earnings_path
    assert_text "Solder Station"
    assert_text "Waiting on a spot-check"
    screenshot "reviewer-pay/earnings"
    scroll_to find("td", text: "Solder Station"), align: :center
    assert_text "$0.40 base + "
    screenshot "reviewer-pay/earnings-breakdown"
    click_on "Open in queue"
    assert_selector ".stat-filter.is-current", text: /2\s+Reviewed by you/
    assert_text "Weather Bot"
    assert_text "Solder Station"
    screenshot "reviewer-pay/reviewed-list"

    sign_in_as admin
    visit review_earnings_path
    assert_text "Weather Bot"
    screenshot "reviewer-pay/admin-payouts"
    accept_confirm { click_on "Mark paid" }
    assert_text "Marked $0.90 paid to #{reviewer.display_name}."
    screenshot "reviewer-pay/admin-paid"
  end
end
