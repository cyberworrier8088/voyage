# frozen_string_literal: true

require "application_system_test_case"

class HackatimeNudgeSystemTest < ApplicationSystemTestCase
  test "an unlinked member sees the connect step and the pinned quest in the journal" do
    user = create_veteran(name: "Tiso", email: "tiso@example.com", slack_id: "U0TISO")
    user.update!(hackatime_access_token: nil)
    create_project(user: user)
    sign_in_as(user)

    visit overview_path(book: "home")

    assert_selector ".home-book.is-open"
    within "#home-book-page-home" do
      assert_selector ".next-step button", text: "Connect Hackatime", visible: :visible
      assert_selector ".quests__task--lit .quests__name", text: "Connect Hackatime", visible: :visible
    end
    screenshot "hackatime-nudge"
  end
end
