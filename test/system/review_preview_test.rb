# frozen_string_literal: true

require "application_system_test_case"

class ReviewPreviewTest < ApplicationSystemTestCase
  setup do
    @project = create_shipped_project(hackatime_names: %w[alpha])
    record_ship_hours(@project, seconds: 12 * 3600, ai_seconds: 3 * 3600)
    sign_in_as create_reviewer
  end

  def fill_approval
    visit review_project_path(@project)
    fill_in "review_decision[approved_hours]", with: "8"
    fill_in "review_decision[hours_justification]", with: "Two evenings are one file open."
    fill_in "review_decision[justification]", with: "Commits match the rest."
    fill_in "review_decision[technical_features]", with: "A parser."
    fill_in "review_decision[message]", with: "Nice parser."
    click_on "Approve"
  end

  test "an approval shows what will be sent before it is sent" do
    fill_approval

    within "[data-review-form-target=preview]" do
      assert_text "Approve"
      assert_text "8.00h"
      assert_text "was 10.00h"
      assert_text "52 coins"
      assert_text "Nice parser."
      assert_text "Commits match the rest."
    end
    assert_not @project.reload.approved?
    screenshot "review-preview-approve"

    click_on "Back to edit"
    assert_no_selector "[data-review-form-target=preview]", visible: true
    assert_not @project.reload.approved?

    click_on "Approve"
    within("[data-review-form-target=preview]") { click_on "Send" }
    assert_text "approved this"
    assert @project.reload.approved?
  end

  test "a rejection preview shows the message and no payout" do
    visit review_project_path(@project, review_kind: "reject")
    fill_in "review_decision[message]", with: "The demo link is dead."
    click_on "Reject"

    within "[data-review-form-target=preview]" do
      assert_text "Reject"
      assert_text "The demo link is dead."
      assert_no_text "coins"
    end
    screenshot "review-preview-reject"

    within("[data-review-form-target=preview]") { click_on "Send" }
    assert_text "rejected this"
    assert @project.reload.rejected?
  end
end
