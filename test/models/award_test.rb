# frozen_string_literal: true

require "test_helper"

class AwardTest < ActiveSupport::TestCase
  # --- The rules the rest of the progression layer rests on ----------------

  test "an award cannot be edited once it is written" do
    award = Award.grant!(user: create_user, kind: :enlisted)

    assert_raises(ActiveRecord::ReadOnlyRecord) { award.update!(coins: 9_999) }
  end

  test "standing cannot be taken away" do
    award = Award.new(user: create_user, kind: :granted, coins: -10, reason: "Oops.")

    assert_not award.valid?
    assert_includes award.errors[:coins].join, "greater than or equal to 0"
  end

  test "a grant has to say why" do
    user = create_user

    assert_not Award.new(user: user, kind: :granted, coins: 50).valid?
    assert Award.new(user: user, kind: :granted, coins: 50, reason: "Ran the workshop.").valid?
  end

  test "an admin can grant the same person twice" do
    user = create_user
    admin = create_user(admin: true)

    Award.grant!(user: user, kind: :granted, actor: admin, coins: 20, reason: "Helped.")
    Award.grant!(user: user, kind: :granted, actor: admin, coins: 20, reason: "Helped again.")

    assert_equal 40, user.coins
  end

  test "a grant carries coins and no ability" do
    user = create_user
    award = Award.grant!(user: user, kind: :granted, coins: 30, reason: "Ran an event.")

    assert_nil award.ability
    assert_equal 0, award.ability_points
    assert_equal({ "might" => 0, "wits" => 0, "craft" => 0, "spirit" => 0 },
                 Award.ability_points_for(user))
  end

  test "the same act is only ever paid for once" do
    user = create_user

    assert_not_nil Award.grant!(user: user, kind: :enlisted)
    assert_nil Award.grant!(user: user, kind: :enlisted)
    assert_equal 1, Award.where(user: user).count
  end

  test "the same act on two different submissions is paid for twice" do
    user = create_user
    first = create_shipped_project(user: user)
    second = create_shipped_project(user: user)

    assert Award.paid?(user: user, kind: :shipped, source: first)
    assert Award.paid?(user: user, kind: :shipped, source: second)
  end

  # --- What the acts actually pay ------------------------------------------

  test "finishing the way in is the first thing that pays" do
    user = create_newcomer

    3.times { user.advance_onboarding! }

    assert user.onboarded?
    assert_equal Award::ACTS["enlisted"].first, user.coins
    assert_equal "Stranger", user.rank
  end

  test "starting a submission pays once, no matter how many are started" do
    user = create_user
    create_project(user: user)
    create_project(user: user)

    assert_equal 1, Award.where(user: user, kind: :drafted).count
  end

  test "shipping pays the owner, even when an admin ships for them" do
    user = create_user
    project = create_project(user: user)
    project.ship!(actor: create_user(admin: true))

    award = Award.find_by(user: user, kind: :shipped)

    assert_equal project, award.source
    assert_equal "might", award.ability
  end

  test "a reship does not pay a second time" do
    project = create_shipped_project
    project.reject!(reviewer: create_reviewer, reason: "Needs a demo.")
    project.reload.ship!(actor: project.user)

    assert_equal 1, Award.where(user: project.user, kind: :shipped).count
  end

  # The one that matters most: the page carrying the bad news has to carry
  # something earned too, or a rejection is purely a loss.
  test "being sent back still pays" do
    project = create_shipped_project
    reviewer = create_reviewer

    project.reject!(reviewer: reviewer, reason: "Needs a demo.")
    award = Award.find_by(user: project.user, kind: :revised)

    assert_not_nil award, "a rejection must leave the participant with something"
    assert_equal reviewer, award.actor
    assert_equal Award::ACTS["revised"].first, award.coins
  end

  test "approval pays more than anything else an act can" do
    project = create_shipped_project
    project.approve!(reviewer: create_reviewer, message: "Good.", justification: nil)

    assert Award.paid?(user: project.user, kind: :approved, source: project)
    assert_equal Award::ACTS.values.map(&:first).max, Award::ACTS["approved"].first
  end

  test "answering a reviewer pays once per submission" do
    project = create_shipped_project
    project.comment!(actor: project.user, body: "Fixed it.", internal: false)
    project.comment!(actor: project.user, body: "And this.", internal: false)

    assert_equal 1, Award.where(user: project.user, kind: :answered).count
  end

  test "a reviewer's own comment pays nobody" do
    project = create_shipped_project
    project.comment!(actor: create_reviewer, body: "Looking.", internal: false)

    assert_not Award.exists?(kind: :answered)
  end

  test "an internal note pays nobody" do
    project = create_shipped_project
    project.comment!(actor: project.user, body: "Psst.", internal: true)

    assert_not Award.exists?(kind: :answered)
  end

  # --- Standing ------------------------------------------------------------

  test "standing is the sum of the ledger and nothing else" do
    project = create_shipped_project
    project.approve!(reviewer: create_reviewer, message: "Good.", justification: nil)
    user = project.user.reload

    expected = %w[drafted shipped approved].sum { |kind| Award::ACTS[kind].first }

    assert_equal expected, user.coins
    assert_equal Award.where(user: user).sum(:coins), user.coins
  end

  test "abilities are the sheet plus everything earned since" do
    user = create_user(might: 4, wits: 3, craft: 2, spirit: 1)
    create_shipped_project(user: user)

    scores = user.ability_scores

    assert_equal 5, scores[:might], "shipping feeds might"
    assert_equal 4, scores[:wits], "drafting feeds wits"
    assert_equal 2, scores[:craft], "nothing has fed craft yet"
    assert_equal 1, scores[:spirit]
  end

  test "rank climbs with standing and stops at the top" do
    assert_equal "Stranger", Keep.rank_for(0)
    assert_equal "Stranger", Keep.rank_for(29)
    assert_equal "Squire", Keep.rank_for(30)
    assert_equal "Legend", Keep.rank_for(900)
    assert_equal "Legend", Keep.rank_for(10_000)
  end

  test "there is a next rank until there is not" do
    assert_equal [ 30, "Squire" ], Keep.next_rank_for(0)
    assert_equal [ 90, "Knight" ], Keep.next_rank_for(30)
    assert_nil Keep.next_rank_for(900), "the top of the track is a state, not a bar stuck at full"
  end

  test "every rank name is one common word" do
    Keep::RANKS.each do |_, name|
      assert_equal 1, name.split.length, "#{name} is more than a word"
      assert name.length <= 9, "#{name} is long enough to be worth doubting"
    end
  end

  test "every kind of award has a rate" do
    assert_equal Award.kinds.keys.sort, Award::ACTS.keys.sort
  end

  # A ledger a cascade can erase is not a ledger.
  test "a user with awards cannot be destroyed" do
    user = create_user
    Award.grant!(user: user, kind: :enlisted)

    assert_not user.destroy
    assert User.exists?(user.id)
  end
end
