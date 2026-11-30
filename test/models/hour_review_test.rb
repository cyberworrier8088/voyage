# frozen_string_literal: true

require "test_helper"

class HourReviewTest < ActiveSupport::TestCase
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

    assert_raises(ArgumentError) { review.correct_hours!(seconds: 4 * 3600, by: admin, reason: " ", member_reason: "Typo.") }
    assert_raises(ArgumentError) { review.correct_hours!(seconds: 4 * 3600, by: admin, reason: "Typo.", member_reason: " ") }
    assert_not review.correct_hours!(seconds: 40 * 3600, by: admin, reason: "Generous.", member_reason: "Generous.")
    assert review.correct_hours!(seconds: 4 * 3600, by: admin, reason: "Typed 10 for 1.0.", member_reason: "A typing mistake.")

    review.reload
    assert_equal 4.0, review.approved_hours
    assert_equal admin, review.corrected_by
    assert_equal "Typed 10 for 1.0.", review.correction_reason
    assert_match(/Corrected from 10.0h to 4.0h/, project.events.where(kind: :hours).last.body)
    assert AdminAction.exists?(action: "hour_review.correct")
  end

  test "correcting a released round repays it at the corrected figure" do
    project = create_shipped_project(hackatime_names: %w[alpha])
    record_ship_hours(project, seconds: 10 * 3600)
    reviewer = create_reviewer
    admin = create_user(admin: true)
    project.approve!(reviewer: reviewer, message: "Good.", justification: nil,
                     hours: project.next_hour_review(reviewer: reviewer))
    review = project.reload.hour_reviews.sole
    user = project.user.reload
    paid = ShopItem.coins_for_hours(10)
    assert project.reward_released?
    assert_equal paid, LedgerEntry.where(user: user, kind: :approved, source: project).sum(:coins)

    coins_before = user.coins
    assert review.correct_hours!(seconds: 4 * 3600, by: admin, reason: "Typed 10 for 1.0.", member_reason: "A typing mistake.")

    corrected = ShopItem.coins_for_hours(4)
    assert_equal coins_before - paid + corrected, user.reload.coins
    assert_equal 1, LedgerEntry.where(user: user, kind: :approval_reversed, source: project).count
    assert_equal corrected, LedgerEntry.where(user: user, kind: :approved, source: project).order(:id).last.coins
    assert_match(/Reward adjusted from #{paid} to #{corrected}/, project.events.where(kind: :commented).last.body)

    assert_nil project.repay_round!(review.reload, actor: admin, reason: "Same figure.")
  end

  test "a reverted or submitted round cannot be corrected" do
    project = create_shipped_project(hackatime_names: %w[alpha])
    record_ship_hours(project, seconds: 10 * 3600)
    admin = create_user(admin: true)
    project.approve!(reviewer: create_reviewer, message: "Good.", justification: nil,
                     hours: project.next_hour_review)
    review = project.reload.hour_reviews.sole

    review.update!(unified_submitted_at: Time.current)
    assert_not review.correct_hours!(seconds: 3600, by: admin, reason: "Late.", member_reason: "Late.")

    review.update!(unified_submitted_at: nil, reverted_at: Time.current)
    assert_not review.correct_hours!(seconds: 3600, by: admin, reason: "Late.", member_reason: "Late.")
  end
end
