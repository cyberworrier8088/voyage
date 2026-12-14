# frozen_string_literal: true

require "test_helper"

class OutcomeTest < ActiveSupport::TestCase
  test "a rejection pays nothing and says so" do
    outcome = Outcome.for(rejected_project)

    assert_equal 0, outcome.coins
    assert_not_predicate outcome, :paid?
  end

  test "a second reship pays nothing and says so" do
    project = rejected_project
    project.ship!(actor: project.user)
    project.update!(status: :rejected)
    project.ship!(actor: project.user)

    outcome = Outcome.for(project.reload)

    assert_equal "Shipped.", outcome.headline
    assert_equal 0, outcome.coins
    assert_not_predicate outcome, :paid?
  end

  test "a second rejection of the same submission pays nothing" do
    project = rejected_project
    project.ship!(actor: project.user)
    project.reload.reject!(reviewer: create_reviewer, reason: "Still 404s.")

    outcome = Outcome.for(project.reload)

    assert_not_predicate outcome, :paid?
    assert_equal "Still 404s.", outcome.verdict_words
  end

  test "a level crossed by this act is announced, and one already held is not" do
    project = approve_with_hours(create_shipped_project, hours: 10)

    assert_predicate Outcome.for(project), :leveled_up?

    user = project.user
    later = create_shipped_project(user: user)
    Quests.settle!(user)
    to_go = Keep.rung_for(user.reload.xp).to_go
    LedgerEntry.grant!(user: user, kind: :granted, coins: to_go, reason: "Test grant") if to_go.positive?
    later = approve_with_hours(later, hours: 1)

    assert_not_predicate Outcome.for(later), :leveled_up?
  end

  private

  def approve_with_hours(project, hours:)
    reviewer = create_reviewer
    record_ship_hours(project, seconds: hours * 3600)
    project.approve!(reviewer: reviewer, message: "Good.", justification: nil,
                     hours: project.next_hour_review(reviewer: reviewer))
    project.reload
  end

  def rejected_project(reason: "Needs a screenshot that loads.")
    project = create_shipped_project
    project.reject!(reviewer: create_reviewer, reason: reason)
    project.reload
  end
end
