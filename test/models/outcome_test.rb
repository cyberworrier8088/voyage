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

  test "a rank crossed by this act is announced, and one already held is not" do
    project = create_shipped_project

    assert_predicate Outcome.for(project), :ranked_up?

    later = create_shipped_project(user: project.user)

    assert_not_predicate Outcome.for(later), :ranked_up?
  end

  private

  def rejected_project(reason: "Needs a screenshot that loads.")
    project = create_shipped_project
    project.reject!(reviewer: create_reviewer, reason: reason)
    project.reload
  end
end
