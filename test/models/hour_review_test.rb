# frozen_string_literal: true

require "test_helper"

class HourReviewTest < ActiveSupport::TestCase
  def hours(seconds) = (seconds / 3600.0).round(1)

  test "AI-coded time counts for a third" do
    computed = HourReview.compute(window_seconds: 45 * 3600, window_ai_seconds: 9 * 3600)

    assert_equal 39.0, hours(computed)
  end

  test "the reduction can be switched off" do
    computed = HourReview.compute(window_seconds: 45 * 3600, window_ai_seconds: 9 * 3600,
                                  ai_reduced: false)

    assert_equal 45.0, hours(computed)
  end

  test "a round only covers the hours tracked since the round before it" do
    project = create_shipped_project
    project.hour_reviews.create!(tracked_seconds: 45 * 3600, previous_tracked_seconds: 0,
                                 computed_seconds: 45 * 3600, approved_seconds: 30 * 3600,
                                 justification: "Commits do not account for 15h.")
    project.hackatime_links.create!(hackatime_project_name: "alpha", counted_seconds: 60 * 3600)

    round = project.reload.next_hour_review

    assert_equal 15.0, round.window_hours
    assert_equal 15.0, round.computed_hours
  end

  test "an earlier round's deduction is never handed back" do
    project = create_shipped_project
    project.hour_reviews.create!(tracked_seconds: 45 * 3600, computed_seconds: 45 * 3600,
                                 approved_seconds: 30 * 3600, justification: "Too thin.")
    project.hackatime_links.create!(hackatime_project_name: "alpha", counted_seconds: 60 * 3600)
    project.reload.next_hour_review.tap { |r| r.approved_seconds = r.computed_seconds }.save!

    assert_equal 45.0, project.reload.approved_hours
    assert_equal 60.0, hours(project.tracked_seconds)
  end

  test "AI hours an earlier round already discounted are not discounted again" do
    project = create_shipped_project
    project.hour_reviews.create!(tracked_seconds: 30 * 3600, ai_seconds: 9 * 3600,
                                 computed_seconds: 24 * 3600, approved_seconds: 24 * 3600)
    project.hackatime_links.create!(hackatime_project_name: "alpha",
                                    counted_seconds: 40 * 3600, ai_seconds: 12 * 3600)

    round = project.reload.next_hour_review

    assert_equal 10.0, round.window_hours
    assert_equal 3.0, round.window_ai_hours
    assert_equal 8.0, round.computed_hours
  end

  test "hours changed from the computed figure need a line saying why" do
    project = create_shipped_project
    review = project.hour_reviews.new(tracked_seconds: 10 * 3600, computed_seconds: 10 * 3600,
                                      approved_seconds: 4 * 3600)

    assert_not review.valid?
    assert_includes review.errors[:justification].to_sentence, "changed"

    review.justification = "Six of those hours are the same file open."

    assert review.valid?
  end

  test "hours nobody tracked cannot be approved, form or no form" do
    review = HourReview.new(tracked_seconds: 10 * 3600, computed_seconds: 10 * 3600,
                            approved_seconds: 40 * 3600, justification: "Generous.")

    assert_not review.valid?
    assert_includes review.errors[:approved_seconds].to_sentence, "more than the 10.0h"
  end

  test "hackatime reporting less than it did before does not go negative" do
    review = HourReview.new(tracked_seconds: 10 * 3600, previous_tracked_seconds: 20 * 3600)

    assert_equal 0, review.window_seconds
    assert_equal 0, review.window_ai_seconds
  end
end
