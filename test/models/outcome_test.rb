# frozen_string_literal: true

require "test_helper"

class OutcomeTest < ActiveSupport::TestCase
  # --- When there is a moment at all ----------------------------------------

  test "a draft has no outcome" do
    assert_nil Outcome.for(create_project)
  end

  test "shipping is one" do
    outcome = Outcome.for(create_shipped_project)

    assert_equal "Shipped.", outcome.headline
    assert_equal 2, outcome.tier
  end

  test "a verdict is one, and approval is the loudest thing on the site" do
    project = create_shipped_project
    project.approve!(reviewer: create_reviewer, message: "Good work.", justification: nil)

    outcome = Outcome.for(project.reload)

    assert_equal "Approved.", outcome.headline
    assert_equal 3, outcome.tier
  end

  # The whole design of the rejection path in one assertion: it gets the panel,
  # it gets the reveal, and it gets no punctuation whatsoever.
  test "a rejection lands in silence" do
    outcome = Outcome.for(rejected_project)

    assert_equal "Sent back.", outcome.headline
    assert_equal 0, outcome.tier
  end

  test "the reviewer's own words come with it" do
    outcome = Outcome.for(rejected_project(reason: "The demo link 404s."))

    assert_equal "The demo link 404s.", outcome.verdict_words
  end

  # --- What the act paid ----------------------------------------------------

  test "a ship reports what it paid" do
    outcome = Outcome.for(create_shipped_project)

    assert_equal LedgerEntry::COIN_VALUES["shipped"], outcome.coins
    assert_predicate outcome, :paid?
  end

  test "a rejection pays nothing and says so" do
    outcome = Outcome.for(rejected_project)

    assert_equal 0, outcome.coins
    assert_not_predicate outcome, :paid?
  end

  # `reshipped` is once per project, so the third ship of the same submission
  # pays nothing and the page must not invent a number that is not in the
  # ledger.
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

  # --- Once per occasion, not once per status -------------------------------

  test "each entry is its own moment" do
    project = rejected_project
    first = Outcome.for(project).key

    project.ship!(actor: project.user)
    project.reload.reject!(reviewer: create_reviewer, reason: "Nearly.")

    assert_not_equal first, Outcome.for(project.reload).key
  end

  # --- The reveal -----------------------------------------------------------

  test "a first ship reveals the badge it earned" do
    outcome = Outcome.for(create_shipped_project)

    assert_predicate outcome, :reveal?
    assert_includes outcome.badges.map(&:key), "first_ship"
  end

  test "a rank crossed by this act is announced, and one already held is not" do
    project = create_shipped_project

    # Drafting is 10 and shipping is 25: the 30-coin rung is crossed by the
    # ship itself, which is exactly what the sentence claims.
    assert_predicate Outcome.for(project), :ranked_up?

    later = create_shipped_project(user: project.user)

    assert_not_predicate Outcome.for(later), :ranked_up?
  end

  test "the summary says the whole thing once" do
    summary = Outcome.for(create_shipped_project).summary

    assert_match(/Shipped\./, summary)
    assert_match(/coins/, summary)
    assert_match(/New badge/, summary)
  end

  private

  def rejected_project(reason: "Needs a screenshot that loads.")
    project = create_shipped_project
    project.reject!(reviewer: create_reviewer, reason: reason)
    project.reload
  end
end
