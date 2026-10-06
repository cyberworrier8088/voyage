# frozen_string_literal: true

require "application_system_test_case"

class WeeklyQuestsSystemTest < ApplicationSystemTestCase
  test "the weekly tab of the journal lists this week's quests" do
    maker = create_veteran(name: "Cornifer", email: "cornifer@example.com", slack_id: "U0MAPMAKER")
    create_devlog(create_project(user: maker))
    sign_in_as(maker)

    visit overview_path
    find(".home-book__cover").click
    find("[role=tab]", text: "Weekly").click

    within "#home-book-page-weekly" do
      assert_selector ".quests__task--done", text: "Post a devlog", visible: :visible
      assert_selector ".quests__task", count: 4
    end
    screenshot "weekly-quests"
  end
end
