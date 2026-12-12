# frozen_string_literal: true

require "application_system_test_case"

class AdminStatsHoverTest < ApplicationSystemTestCase
  test "hovering or focusing a stat card shows how its figure is calculated" do
    sign_in_as(create_user(admin: true))
    visit admin_stats_path

    first_card = find(".stat", text: "Signups")
    first_card.hover
    assert_selector "#stat-about-signups", visible: true, text: "selected range"
    screenshot "admin_stats_hover_first"

    last_card = find(".stat", text: "Daily / monthly")
    last_card.hover
    assert_selector "#stat-about-daily-monthly", visible: true, text: "target is 20%"
    screenshot "admin_stats_hover_last"

    page.execute_script("document.activeElement.blur(); window.scrollTo(0, 0)")
    find("body").hover
    page.execute_script("document.querySelector('.stat--about').focus()")
    assert_selector "#stat-about-signups", visible: true
  end
end
