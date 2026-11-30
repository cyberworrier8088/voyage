# frozen_string_literal: true

require "application_system_test_case"

class NotificationHistorySystemTest < ApplicationSystemTestCase
  test "a member opens the full history from the bell" do
    member = create_user(name: "Hornet")
    Notification.record!(user: member, kind: :coins, title: "Your balance went down by 12 coins",
                         body: "Duplicate payout.", path: "/home")
    Notification.record!(user: member, kind: :campaign, title: "You finished a step on Greenpath",
                         body: "Ship a project with a devlog.", path: "/home")
    sign_in_as member

    visit overview_path
    find("[aria-label^='Notifications']").click
    click_on "See all notifications"

    assert_text "You finished a step on Greenpath"
    assert_text "Duplicate payout."
    screenshot "notification_history"
  end
end
