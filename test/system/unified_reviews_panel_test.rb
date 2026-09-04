# frozen_string_literal: true

require "application_system_test_case"

class UnifiedReviewsPanelTest < ApplicationSystemTestCase
  setup do
    @admin = create_user(admin: true)
    @reviewer = create_reviewer
    @project = create_shipped_project
    @project.approve!(reviewer: @reviewer, message: "Good.", justification: "Checked.",
                      hours: @project.next_hour_review(reviewer: @reviewer))
    @review = @project.reload.hour_reviews.sole
    @review.update!(airtable_record_id: "recExp", exported_at: Time.current)
  end

  def with_ysws
    config = Rails.application.config.airtable
    config.pat = "pat-test"
    config.ysws_base_id = "appYsws"
    yield
  ensure
    config.pat = nil
    config.ysws_base_id = nil
  end

  test "an admin walks the panel to the record page and reverts with a reason" do
    stub_airtable(airtable_url("/v0/appYsws/#{ERB::Util.url_encode('YSWS Project Submission')}/recExp"),
                  { id: "recExp", createdTime: "2026-09-01T00:00:00.000Z",
                    fields: { "Email" => "someone@example.com",
                              "Optional - Override Hours Spent" => 10,
                              "Automation - Submit to Unified YSWS" => false } })
    stub_airtable(airtable_url("/v0/meta/bases/appYsws/tables"),
                  { tables: [ { id: "tblY", name: "YSWS Project Submission" } ] })

    with_ysws do
      sign_in_as(@admin)
      visit "/review"
      click_on "Unified DB reviews"

      assert_text(/awaiting second pass \(1\)/i)
      assert_text @project.title
      screenshot "unified-reviews-index"

      click_on "Open"
      assert_text "Every field, as the base holds it right now."
      assert_text "someone@example.com"
      assert_selector "a", text: "Airtable record ↗"
      screenshot "unified-reviews-record"

      fill_in "Reason", with: "The demo link is dead.", match: :first
      accept_confirm { click_on "Revert" }

      assert_text "Approval reverted; the submitter has the reason."
      screenshot "unified-reviews-reverted"
    end

    assert @project.reload.rejected?
    assert @review.reload.reverted?
  ensure
    Rails.cache.delete("airtable/appYsws/table_id/YSWS Project Submission")
  end

  test "a reviewer and a participant never see the panel link" do
    sign_in_as(@reviewer)
    visit "/review"
    assert_text "The queue"
    assert_no_link "Unified DB reviews"

    sign_in_as(create_user)
    visit "/home"
    assert_no_link "Unified DB reviews"
  end
end
