# frozen_string_literal: true

require "test_helper"

class WeeklyQuestsTest < ActionDispatch::IntegrationTest
  setup do
    travel_to Time.zone.local(2026, 10, 7, 12)
    @user = create_user(name: "Quirrel", time_zone: "UTC")
  end

  test "comments on other people's devlogs pay once per week and show done on the board" do
    others = %w[hornet zote elderbug].map { |name| create_devlog(create_project(user: create_user(username: name))) }
    @user.update!(username: "quirrel")
    own = create_devlog(create_project(user: @user))
    sign_in_as(@user)

    post devlog_comments_path(own), params: { body: "Note to self." }
    post devlog_comments_path(others[0]), params: { body: "The map tiles look great." }
    assert_equal 0, weekly_paid("weekly_comments")

    post devlog_comments_path(others[1]), params: { body: "How did you wire the motor?" }
    post devlog_comments_path(others[2]), params: { body: "Nice fix." }

    assert_equal 1, weekly_paid("weekly_comments")
    assert_equal 1, LedgerEntry.find_by!(source: WeeklyQuestCompletion.find_by!(quest_key: "weekly_comments")).coins

    get overview_path
    assert_select "#home-book-page-weekly .quests__task--done .quests__name", text: "Comment on 2 others' devlogs"
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/weekly_quests.html"), response.body)

    travel 7.days
    post devlog_comments_path(others[0]), params: { body: "Back again." }
    post devlog_comments_path(others[1]), params: { body: "Still watching this." }
    assert_equal 2, weekly_paid("weekly_comments")
  end

  test "Hackatime time pays the week the day belongs to, even when fetched the next Monday" do
    ActivityDay.record!(user: @user, on: Date.new(2026, 10, 5), seconds: 3 * 3600)
    assert_equal 0, weekly_paid("weekly_hours")

    travel_to Time.zone.local(2026, 10, 12, 1)
    ActivityDay.record!(user: @user, on: Date.new(2026, 10, 11), seconds: 2 * 3600)

    completion = WeeklyQuestCompletion.find_by!(user: @user, quest_key: "weekly_hours")
    assert_equal Date.new(2026, 10, 5), completion.week_of
    assert_equal 2, LedgerEntry.find_by!(source: completion).coins
  end

  test "the devlog quest pays the week a devlog was posted, once it's approved, however long review takes" do
    project = create_project(user: @user)
    devlogs = Array.new(2) { create_devlog(project) }
    assert_equal 0, weekly_paid("weekly_devlog")

    rejected = create_devlog(create_project(user: @user))
    rejected.update!(status: :rejected)
    assert_equal 0, weekly_paid("weekly_devlog")

    travel 3.weeks do
      devlogs.each { it.update!(status: :approved) }
    end
    assert_equal 1, weekly_paid("weekly_devlog")
    assert_equal Date.new(2026, 10, 5), WeeklyQuestCompletion.find_by!(quest_key: "weekly_devlog").week_of

    devlogs.each { it.update!(status: :pending) }
    assert_nil LedgerEntry.live_grant(user: @user, kind: :weekly_quest,
                                      source: WeeklyQuestCompletion.find_by!(quest_key: "weekly_devlog"))
    File.write(Rails.root.join("tmp/screenshots/weekly_devlog_quest_ledger.json"),
               @user.ledger_entries.oldest_first.pluck(:kind, :coins).to_json)
  end

  test "weeks after the program ends pay nothing, while the last week still pays once its devlog is approved" do
    Setting.current.update!(program_ends_on: Date.new(2026, 10, 9))
    last_week = create_devlog(create_project(user: @user))

    travel_to Time.zone.local(2026, 10, 14, 12)
    late = create_devlog(create_project(user: @user))
    ActivityDay.record!(user: @user, on: Date.new(2026, 10, 13), seconds: 6 * 3600)
    [ last_week, late ].each { it.update!(status: :approved) }

    assert_equal [ Date.new(2026, 10, 5) ], WeeklyQuestCompletion.where(user: @user).pluck(:week_of)
    assert_equal 2, @user.ledger_entries.weekly_quest.sum(:coins)
  end

  test "a liker keeps the like quest coin when the owner deletes a liked devlog" do
    owners = %w[hornet zote elderbug].map { |name| create_user(username: name) }
    devlogs = owners.map { |owner| create_devlog(create_project(user: owner)) }
    sign_in_as(@user)
    devlogs.each { |devlog| post devlog_like_path(devlog) }
    assert_equal 1, weekly_paid("weekly_cheer")

    sign_in_as(owners[0])
    delete project_devlog_path(devlogs[0].project, devlogs[0])
    assert_not Devlog.exists?(devlogs[0].id)

    completion = WeeklyQuestCompletion.find_by!(user: @user, quest_key: "weekly_cheer")
    assert LedgerEntry.live_grant(user: @user, kind: :weekly_quest, source: completion)
    File.write(Rails.root.join("tmp/screenshots/like_quest_after_devlog_delete.txt"),
               LedgerEntry.where(user: @user).pluck(:kind, :coins).inspect)
  end

  private

  def weekly_paid(key)
    LedgerEntry.where(user: @user, kind: :weekly_quest, source: WeeklyQuestCompletion.where(quest_key: key)).count
  end
end
