# frozen_string_literal: true

require "application_system_test_case"

class DevlogShipFilterSystemTest < ApplicationSystemTestCase
  setup do
    travel_to(Time.zone.local(2026, 11, 30, 12)) { @project = create_project(user: create_veteran(username: "quirrel")) }
    travel_to(Time.zone.local(2026, 12, 1, 12)) do
      create_devlog(@project, body: "Parsed the tracking number and printed the carrier it belongs to.")
    end
    travel_to(Time.zone.local(2026, 12, 2, 12)) { @project.ship!(actor: @project.user) }
    travel_to(Time.zone.local(2026, 12, 3, 12)) { release_project(@project.reload) }
    travel_to(Time.zone.local(2026, 12, 4, 12)) do
      create_devlog(@project.reload, body: "Saved packages to a JSON file so they can be checked again later.")
    end
    travel_to(Time.zone.local(2026, 12, 5, 12)) { @project.reload.ship!(actor: @project.user, summary: "Saved packages.") }
  end

  test "a visitor opens one ship's devlogs from the timeline and goes back to all of them" do
    visit project_path(@project)
    assert_selector ".devlog-timeline > li", count: 4
    screenshot "devlog_ship_timeline"

    click_link "Ship 2"
    assert_current_path project_path(@project, ship: 2)
    assert_selector ".devlog-timeline > li", count: 1
    assert_text "JSON file"
    assert_no_text "tracking number"
    screenshot "devlog_ship_filter"

    click_link "All devlogs"
    assert_current_path project_path(@project)
    assert_selector ".devlog-timeline > li", count: 4
  end
end
