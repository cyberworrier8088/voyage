# frozen_string_literal: true

require "test_helper"

class ProjectRevertTest < ActiveSupport::TestCase
  setup do
    @admin = create_user(admin: true)
    @reviewer = create_reviewer
  end

  def approve_with_hours(project, seconds: 10 * 3600)
    record_ship_hours(project, seconds: seconds)
    project.approve!(reviewer: @reviewer, message: "Good.", justification: "Checked.",
                     hours: project.next_hour_review(reviewer: @reviewer))
    project.reload
  end

  test "a revert rejects the project, stamps the round, and claws the reward back" do
    project = approve_with_hours(create_shipped_project)
    user = project.user.reload
    before = user.coins

    assert project.revert!(actor: @admin, reason: "The demo link is dead.")

    project.reload
    assert project.rejected?
    assert_not project.reward_released?
    assert_not project.high_quality?
    assert project.shippable?

    review = project.hour_reviews.sole
    assert review.reverted?
    assert_equal @admin.id, review.reverted_by_id

    assert_equal before - LedgerEntry::COIN_VALUES["approved"], user.reload.coins

    event = project.events.shared.where(kind: :reverted).sole
    assert_equal "The demo link is dead.", event.body
    assert_equal review.id, event.details["hour_review_id"]
    assert_equal LedgerEntry::COIN_VALUES["approved"], event.details["clawed_coins"]
    assert AdminAction.exists?(action: "project.revert")
  end

  test "a revert claws the quality gem back too" do
    project = create_shipped_project
    project.approve!(reviewer: @reviewer, message: "Great.", justification: nil,
                     high_quality: true)
    user = project.user.reload
    gems = user.gems

    project.reload.revert!(actor: @admin, reason: "Not actually finished.")

    assert_equal gems - 1, user.reload.gems
    assert_equal 0, project.reload.send(:gems_released)
  end

  test "reverting twice is refused the second time" do
    project = approve_with_hours(create_shipped_project)

    assert project.revert!(actor: @admin, reason: "First.")
    assert_not project.reload.revert!(actor: @admin, reason: "Second.")
    assert_equal 1, LedgerEntry.where(kind: :approval_reversed).count
  end

  test "reverting before release claws nothing" do
    project = create_shipped_project(hackatime_names: [ "thing" ])
    project.update_columns(integrity_status: Project.integrity_statuses[:pending])
    project.reload.approve!(reviewer: @reviewer, message: "Good.", justification: nil)
    user = project.user.reload
    before = user.coins

    assert_not project.reload.reward_released?
    assert project.revert!(actor: @admin, reason: "Held and reverted.")

    assert_equal before, user.reload.coins
    assert_empty LedgerEntry.where(kind: :approval_reversed)
  end

  test "the integrity webhook cannot pay a reverted project" do
    project = approve_with_hours(create_shipped_project)
    project.revert!(actor: @admin, reason: "Second pass failed.")
    user = project.user.reload
    before = user.coins

    assert_nil project.reload.send(:grant_release!)
    assert_equal before, user.reload.coins
  end

  test "the next round after a revert covers the reverted round's window again" do
    project = approve_with_hours(create_shipped_project(hackatime_names: %w[thing]), seconds: 10 * 3600)
    reverted = project.current_ship_snapshot
    project.revert!(actor: @admin, reason: "Hours look wrong.")

    project.reload.ship!(actor: project.user)
    project.reload

    assert_equal 0, project.approved_seconds
    assert_equal reverted.window_start_at, project.current_ship_snapshot.window_start_at
    assert_equal project.shipped_at, project.current_ship_snapshot.window_end_at
  end

  test "a re-approval after a revert pays again, exactly once" do
    project = approve_with_hours(create_shipped_project)
    user = project.user
    project.revert!(actor: @admin, reason: "Try again.")
    after_revert = user.reload.coins

    project.reload.ship!(actor: user)
    project.reload.approve!(reviewer: @reviewer, message: "Better.", justification: nil)

    expected = after_revert + LedgerEntry::COIN_VALUES["reshipped"] +
               LedgerEntry::COIN_VALUES["approved"]
    assert_equal expected, user.reload.coins
    assert_equal 1, LedgerEntry.where(user: user, kind: :approved, generation: 1).count

    assert_nil project.reload.send(:grant_release!), "a second release must pay nothing more"
    assert_equal expected, user.reload.coins
  end

  test "a revert claws an already-paid devlog and a re-release pays it back" do
    project = create_shipped_project(hackatime_names: [ "thing" ])
    devlog = create_devlog(project)
    devlog.approve!(reviewer: @reviewer)
    approve_with_hours(project.reload, seconds: 20 * 3600)
    user = project.user

    assert devlog.reload.paid?

    project.reload.revert!(actor: @admin, reason: "Clawed.")

    assert_not devlog.reload.paid?

    project.reload.ship!(actor: user)
    project.reload.approve!(reviewer: @reviewer, message: "Fine.", justification: nil)

    assert devlog.reload.paid?
    assert_equal 2, LedgerEntry.where(kind: :devlogged, source: devlog).count
    assert_equal 1, LedgerEntry.where(kind: :devlog_reversed, source: devlog).count
  end
end
