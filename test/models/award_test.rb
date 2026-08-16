# frozen_string_literal: true

require "test_helper"

class AwardTest < ActiveSupport::TestCase
  # --- The rules the rest of the progression layer rests on ----------------

  test "an award cannot be edited once it is written" do
    award = Award.grant!(user: create_user, kind: :onboarding_completed)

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

  test "the same act is only ever paid for once" do
    user = create_user

    assert_not_nil Award.grant!(user: user, kind: :onboarding_completed)
    assert_nil Award.grant!(user: user, kind: :onboarding_completed)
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

  # Onboarding ends with the walkthrough, so the form's last step pays nothing
  # on its own. ToursController writes the award; see tour_test.
  test "finishing the onboarding form pays nothing until the walk is done" do
    user = create_newcomer

    3.times { user.advance_onboarding! }

    assert user.onboarded?
    assert_equal 0, user.coins

    Award.grant!(user: user, kind: :onboarding_completed)

    assert_equal Award::ACTS["onboarding_completed"], user.reload.coins
    assert_equal "Stranger", user.rank
  end

  test "starting a submission pays once, no matter how many are started" do
    user = create_user
    create_project(user: user)
    create_project(user: user)

    assert_equal 1, Award.where(user: user, kind: :first_project_created).count
  end

  test "shipping pays the owner, even when an admin ships for them" do
    user = create_user
    project = create_project(user: user)
    project.ship!(actor: create_user(admin: true))

    award = Award.find_by(user: user, kind: :shipped)

    assert_equal project, award.source
  end

  test "a reship does not pay a second time" do
    project = create_shipped_project
    project.reject!(reviewer: create_reviewer, reason: "Needs a demo.")
    project.reload.ship!(actor: project.user)

    assert_equal 1, Award.where(user: project.user, kind: :shipped).count
  end

  # A rejection pays nothing by itself. The work it asks for is the reship,
  # and that is what carries the coins.
  test "a rejection pays nothing, and the reship that answers it pays" do
    project = create_shipped_project
    reviewer = create_reviewer

    project.reject!(reviewer: reviewer, reason: "Needs a demo.")
    assert_not Award.exists?(user: project.user, kind: :reshipped)

    project.update!(status: :draft)
    project.ship!(actor: project.user)
    award = Award.find_by(user: project.user, kind: :reshipped)

    assert_not_nil award, "shipping again after a verdict has to pay"
    assert_equal Award::ACTS["reshipped"], award.coins
  end

  test "approval pays more than anything else an act can" do
    project = create_shipped_project
    project.approve!(reviewer: create_reviewer, message: "Good.", justification: nil)

    assert Award.paid?(user: project.user, kind: :approved, source: project)
    assert_equal Award::ACTS.values.max, Award::ACTS["approved"]
  end

  # Talking is not an act. Replying to a reviewer used to pay, which paid for
  # typing rather than for work.
  test "commenting pays nobody, whoever writes it" do
    project = create_shipped_project
    project.comment!(actor: project.user, body: "Fixed it.", internal: false)
    project.comment!(actor: create_reviewer, body: "Looking.", internal: false)
    project.comment!(actor: project.user, body: "Psst.", internal: true)

    assert_equal 0, project.user.awards.where.not(kind: %i[first_project_created shipped]).count
  end

  # --- Standing ------------------------------------------------------------

  test "standing is the sum of the ledger and nothing else" do
    project = create_shipped_project
    project.approve!(reviewer: create_reviewer, message: "Good.", justification: nil)
    user = project.user.reload

    expected = %w[first_project_created shipped approved].sum { |kind| Award::ACTS[kind] }

    assert_equal expected, user.coins
    assert_equal Award.where(user: user).sum(:coins), user.coins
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
    Award.grant!(user: user, kind: :onboarding_completed)

    assert_not user.destroy
    assert User.exists?(user.id)
  end
end
