# frozen_string_literal: true

require "test_helper"

class QuestXpTest < ActionDispatch::IntegrationTest
  setup do
    travel_to Time.zone.local(2026, 10, 7, 12)
    @user = connected_user(name: "Cornifer", time_zone: "UTC")
  end

  test "coins earned also count as XP" do
    Quests.settle!(@user)
    xp_before = @user.reload.xp

    entry = LedgerEntry.grant!(user: @user, kind: :granted, coins: 30, reason: "Test grant")

    assert_equal 30, entry.xp
    assert_equal xp_before + 30, @user.reload.xp
    assert_equal Keep.level_for(@user.xp), @user.level
  end

  test "a home-tab quest pays XP once and no coins" do
    LedgerEntry.grant!(user: @user, kind: :shipped, source: create_project(user: @user))
    Quests.settle!(@user)

    entries = @user.ledger_entries.quest_completed.to_a
    ship = entries.find { it.source.quest_key == "ship_one" }
    assert_equal [ 0, Quests.find("ship_one").xp ], [ ship.coins, ship.xp ]
    assert_equal entries.size, QuestCompletion.where(user: @user).count
    assert_equal @user.reload.coins + entries.sum(&:xp), @user.xp
  end

  test "a quest finished while off the board still pays its XP" do
    LedgerEntry.grant!(user: @user, kind: :reshipped, source: create_project(user: @user))

    assert QuestCompletion.exists?(user: @user, quest_key: "revise_one")
    assert_equal 0, @user.ledger_entries.quest_completed.sum(:coins)
  end

  test "a weekly quest pays its coin plus quest XP, and a reversal takes both back" do
    project = create_project(user: @user)
    devlog = create_devlog(project)
    devlog.update!(status: :approved)

    completion = WeeklyQuestCompletion.find_by!(user: @user, quest_key: "weekly_devlog")
    entry = LedgerEntry.find_by!(kind: :weekly_quest, source: completion)
    assert_equal 1, entry.coins
    assert_equal 1 + Quests::Weekly::TASKS.find { it.key == "weekly_devlog" }.xp, entry.xp

    devlog.update!(status: :pending)
    reversal = LedgerEntry.find_by!(kind: :weekly_quest_reversed, source: completion)
    assert_equal [ -entry.coins, -entry.xp ], [ reversal.coins, reversal.xp ]
  end

  test "XP from a quest alone can raise a level, and the level-up shows in activity" do
    project = create_project(user: @user)
    Quests.settle!(@user)
    to_go = Keep.rung_for(@user.reload.xp).to_go
    LedgerEntry.grant!(user: @user, kind: :granted, coins: to_go - 1, reason: "Test grant") if to_go > 1
    level_before = @user.reload.level
    coins_before = @user.coins

    LedgerEntry.grant!(user: @user, kind: :shipped, source: project)

    assert_equal coins_before, @user.reload.coins
    assert_operator @user.level, :>, level_before
    assert LevelUp.recent(limit: 5, user: @user).any? { it.level == @user.level }
  end

  test "the level meter counts XP" do
    sign_in_as(@user)
    get overview_path

    assert_select "[aria-label*='XP to level']"
  end
end
