# frozen_string_literal: true

require "test_helper"

class ReviewReturnTest < ActiveSupport::TestCase
  setup do
    @project = create_shipped_project
    @reviewer = create_reviewer
    @admin = create_user(admin: true)
    @project.approve!(reviewer: @reviewer, message: "Good.", justification: nil,
                      hours: @project.next_hour_review(reviewer: @reviewer))
    @review = @project.reload.hour_reviews.sole
    @review.update!(airtable_record_id: "recExp", exported_at: Time.current)
  end

  def with_ysws
    config = Rails.application.config.airtable
    was = config.ysws_base_id
    config.ysws_base_id = "appYsws"
    with_airtable { yield }
  ensure
    config.ysws_base_id = was
  end

  def record_url = airtable_url("/v0/appYsws/#{ERB::Util.url_encode('YSWS Project Submission')}/recExp")

  test "an Airtable failure leaves the return open" do
    review_return = ReviewReturn.create!(hour_review: @review, requested_by: @admin,
                                         reason: "Too thin.")
    stub_airtable(record_url, { error: { type: "NOT_FOUND" } }, status: 404)

    assert_raises(Airtable::Client::Refused) do
      with_ysws { review_return.resolve!({ technical_features: "Fixed." }, by: @reviewer) }
    end
    assert_not review_return.reload.resolved?
    assert_not_equal "Fixed.", @review.reload.technical_features
  end

  test "resolving twice is refused without a second Airtable write" do
    review_return = ReviewReturn.create!(hour_review: @review, requested_by: @admin,
                                         reason: "Too thin.")
    review_return.update!(resolved_at: Time.current, corrected_justification: "Done.")

    assert_not review_return.resolve!({ technical_features: "Again." }, by: @reviewer)
  end
end
