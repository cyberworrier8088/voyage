# frozen_string_literal: true

require "application_system_test_case"

class QuestXpBoardTest < ApplicationSystemTestCase
  test "home-tab quests show XP, weekly quests show coins and XP, and the level meter counts XP" do
    user = connected_user(name: "Cornifer")
    user.update!(tour_seen_at: 2.days.ago)
    2.times { create_project(user: user) }

    week = (0...Quests::CATALOGUE.length).find do |n|
      Quests.board(user, on: Date.current + n.weeks).any? { it.key == "draft_two" }
    end
    travel_to(Time.current + week.weeks)
    sign_in_as(user)

    visit overview_path(book: "home")
    assert_selector "#home-book-page-home .quests__reward--xp", text: "XP"
    assert_selector "[aria-label*='XP to level']", visible: :all
    screenshot "quest-xp-home"

    visit overview_path(book: "weekly")
    assert_selector "#home-book-page-weekly .quests__reward--xp", text: "+3 XP", count: Quests::Weekly::TASKS.size
    screenshot "quest-xp-weekly"
  end
end
