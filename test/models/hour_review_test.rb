# frozen_string_literal: true

require "test_helper"

class HourReviewTest < ActiveSupport::TestCase
  def hours(seconds) = (seconds / 3600.0).round(1)

  test "AI-coded time counts for a third" do
    computed = HourReview.compute(tracked_seconds: 45 * 3600, ai_seconds: 9 * 3600)

    assert_equal 39.0, hours(computed)
  end

  test "the reduction can be switched off" do
    computed = HourReview.compute(tracked_seconds: 45 * 3600, ai_seconds: 9 * 3600,
                                  ai_reduced: false)

    assert_equal 45.0, hours(computed)
  end

  test "a round covers exactly the hours in its ship's snapshot" do
    project = create_shipped_project(hackatime_names: %w[alpha])
    record_ship_hours(project, seconds: 15 * 3600, ai_seconds: 3 * 3600)

    round = project.next_hour_review

    assert_equal project.current_ship_snapshot, round.ship_snapshot
    assert_equal 15.0, round.tracked_hours
    assert_equal 3.0, round.ai_hours
    assert_equal 13.0, round.computed_hours
  end

  test "a reship's window opens where the last approved round closed" do
    project = create_shipped_project(hackatime_names: %w[alpha])
    first = project.current_ship_snapshot
    record_ship_hours(project, seconds: 45 * 3600)
    project.approve!(reviewer: create_reviewer, message: "Good.", justification: nil,
                     hours: project.next_hour_review)
    project.reload.update!(status: :rejected)

    project.ship!(actor: project.user)
    second = project.reload.current_ship_snapshot

    assert_equal first.window_end_at, second.window_start_at
    assert_equal project.shipped_at, second.window_end_at
  end

  test "a rejected ship's hours stay in the next window" do
    project = create_shipped_project(hackatime_names: %w[alpha])
    first = project.current_ship_snapshot
    project.reject!(reviewer: create_reviewer, reason: "Not yet.")

    project.reload.ship!(actor: project.user)

    assert_equal first.window_start_at, project.reload.current_ship_snapshot.window_start_at
  end

  test "a first ship counts from the user's start date, not the program default" do
    Setting.current.update!(default_hackatime_start_on: Date.new(2026, 5, 20))
    user = create_user(hackatime_start_on: Date.new(2026, 8, 1))

    project = create_shipped_project(user: user, hackatime_names: %w[alpha])

    assert_equal Time.zone.local(2026, 8, 1), project.current_ship_snapshot.window_start_at
    assert_equal Date.new(2026, 8, 1), project.current_ship_snapshot.counting_start_on
  end

  test "changing the start date after a ship leaves its window alone" do
    user = create_user(hackatime_start_on: Date.new(2026, 8, 1))
    project = create_shipped_project(user: user, hackatime_names: %w[alpha])

    user.update!(hackatime_start_on: Date.new(2026, 1, 1))

    assert_equal Time.zone.local(2026, 8, 1), project.reload.current_ship_snapshot.window_start_at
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

  test "AI seconds above the tracked total are capped, never negative" do
    review = HourReview.new(tracked_seconds: 10 * 3600, ai_seconds: 20 * 3600)

    assert_equal 10 * 3600, review.window_ai_seconds
    assert_equal 0, review.typed_seconds
  end

  test "a correction needs a reason and stays within the window" do
    project = create_shipped_project(hackatime_names: %w[alpha])
    record_ship_hours(project, seconds: 10 * 3600)
    reviewer = create_reviewer
    admin = create_user(admin: true)
    project.approve!(reviewer: reviewer, message: "Good.", justification: nil,
                     hours: project.next_hour_review(reviewer: reviewer))
    review = project.reload.hour_reviews.sole

    assert_raises(ArgumentError) { review.correct_hours!(seconds: 4 * 3600, by: admin, reason: " ") }
    assert_not review.correct_hours!(seconds: 40 * 3600, by: admin, reason: "Generous.")
    assert review.correct_hours!(seconds: 4 * 3600, by: admin, reason: "Typed 10 for 1.0.")

    review.reload
    assert_equal 4.0, review.approved_hours
    assert_equal admin, review.corrected_by
    assert_equal "Typed 10 for 1.0.", review.correction_reason
    assert_match(/Corrected from 10.0h to 4.0h/, project.events.where(kind: :hours).last.body)
    assert AdminAction.exists?(action: "hour_review.correct")
  end

  test "a reverted or submitted round cannot be corrected" do
    project = create_shipped_project(hackatime_names: %w[alpha])
    record_ship_hours(project, seconds: 10 * 3600)
    admin = create_user(admin: true)
    project.approve!(reviewer: create_reviewer, message: "Good.", justification: nil,
                     hours: project.next_hour_review)
    review = project.reload.hour_reviews.sole

    review.update!(unified_submitted_at: Time.current)
    assert_not review.correct_hours!(seconds: 3600, by: admin, reason: "Late.")

    review.update!(unified_submitted_at: nil, reverted_at: Time.current)
    assert_not review.correct_hours!(seconds: 3600, by: admin, reason: "Late.")
  end
end
