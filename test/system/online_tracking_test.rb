# frozen_string_literal: true

require "application_system_test_case"

class OnlineTrackingSystemTest < ApplicationSystemTestCase
  test "an open page sends a heartbeat that shows on the online tab" do
    member = create_veteran
    sign_in_as(member)
    visit shop_path

    assert eventually { PageActivity.exists?(user: member, page: "shop#show") }, "no heartbeat recorded for the shop"

    Capybara.reset_sessions!
    sign_in_as(create_user(admin: true))
    visit admin_stats_path(tab: "online")
    assert_selector "[data-testid=online-now] .tally", text: "1"
    assert_text "shop#show"
    page.current_window.resize_to(1400, 1900)
    screenshot "admin_stats_online"
  end
end
