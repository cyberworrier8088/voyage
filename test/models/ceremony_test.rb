# frozen_string_literal: true

require "test_helper"

class CeremonyTest < ActiveSupport::TestCase
  # --- When there is a moment at all ----------------------------------------

  test "a draft has no ceremony" do
    assert_nil Ceremony.for(create_project)
  end

  test "shipping is one" do
    ceremony = Ceremony.for(create_shipped_project)

    assert_equal "Shipped.", ceremony.headline
    assert_equal 2, ceremony.tier
  end

  test "a verdict is one, and approval is the loudest thing on the site" do
    project = create_shipped_project
    project.approve!(reviewer: create_reviewer, message: "Good work.", justification: nil)

    ceremony = Ceremony.for(project.reload)

    assert_equal "Approved.", ceremony.headline
    assert_equal 3, ceremony.tier
  end

  # The whole design of the rejection path in one assertion: it gets the panel,
  # it gets the reveal, and it gets no punctuation whatsoever.
  test "a rejection lands in silence" do
    ceremony = Ceremony.for(rejected_project)

    assert_equal "Sent back.", ceremony.headline
    assert_equal 0, ceremony.tier
  end

  test "the reviewer's own words come with it" do
    ceremony = Ceremony.for(rejected_project(reason: "The demo link 404s."))

    assert_equal "The demo link 404s.", ceremony.verdict_words
  end

  # --- What the act paid ----------------------------------------------------

  test "a ship reports what it paid" do
    ceremony = Ceremony.for(create_shipped_project)

    assert_equal Award::ACTS["shipped"].first, ceremony.coins
    assert_equal "Might", ceremony.ability_name
    assert_predicate ceremony, :paid?
  end

  test "a rejection reports the revising award, because it was really granted" do
    ceremony = Ceremony.for(rejected_project)

    assert_equal Award::ACTS["revised"].first, ceremony.coins
    assert_predicate ceremony, :paid?
  end

  # `shipped` and `revised` are once-per-project. A page that said "+25 coins"
  # on every reship would be inventing a number that is not in the ledger.
  test "a reship pays nothing and says so" do
    project = rejected_project
    project.ship!(actor: project.user)

    ceremony = Ceremony.for(project.reload)

    assert_equal "Shipped.", ceremony.headline
    assert_equal 0, ceremony.coins
    assert_not_predicate ceremony, :paid?
  end

  test "a second rejection of the same submission pays nothing" do
    project = rejected_project
    project.ship!(actor: project.user)
    project.reload.reject!(reviewer: create_reviewer, reason: "Still 404s.")

    ceremony = Ceremony.for(project.reload)

    assert_not_predicate ceremony, :paid?
    assert_equal "Still 404s.", ceremony.verdict_words
  end

  # --- Once per occasion, not once per status -------------------------------

  test "each entry is its own moment" do
    project = rejected_project
    first = Ceremony.for(project).key

    project.ship!(actor: project.user)
    project.reload.reject!(reviewer: create_reviewer, reason: "Nearly.")

    assert_not_equal first, Ceremony.for(project.reload).key
  end

  # --- The reveal -----------------------------------------------------------

  test "a first ship reveals the badge it earned" do
    ceremony = Ceremony.for(create_shipped_project)

    assert_predicate ceremony, :reveal?
    assert_includes ceremony.badges.map(&:key), "first_ship"
  end

  test "a rank crossed by this act is announced, and one already held is not" do
    project = create_shipped_project

    # Drafting is 10 and shipping is 25: the 30-coin rung is crossed by the
    # ship itself, which is exactly what the sentence claims.
    assert_predicate Ceremony.for(project), :ranked_up?

    later = create_shipped_project(user: project.user)

    assert_not_predicate Ceremony.for(later), :ranked_up?
  end

  test "the summary says the whole thing once" do
    summary = Ceremony.for(create_shipped_project).summary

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
