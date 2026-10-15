# frozen_string_literal: true

require "application_system_test_case"

class GameFeelTest < ApplicationSystemTestCase
  setup do
    Setting.current.update!(default_hackatime_start_on: Date.new(2026, 6, 1))

    @maker = create_user(name: "Cornifer", email: "cornifer@example.com", slack_id: "U0MAPMAKER")

    create_project(user: @maker, title: "Wayward Compass",
                   description: "A pocket cartographer that redraws the map as you walk it.",
                   hackatime_names: %w[wayward-compass])
  end

  test "the ship moment deals itself out and leaves nothing behind" do
    project = @maker.projects.first
    project.ship!(actor: @maker)
    reviewer = create_reviewer
    record_ship_hours(project, seconds: 4 * 3600)
    project.approve!(reviewer: reviewer, message: "Good.", justification: nil,
                     hours: project.next_hour_review(reviewer: reviewer))
    sign_in_as(@maker)
    visit project_path(project)

    assert_selector ".outcome[data-outcome-played]"

    assert_no_selector ".outcome--staged"
    assert_no_selector ".outcome__step--waiting", visible: :all
    assert_selector ".outcome .meter", visible: :all

    screenshot "25-ship-moment"
  end

  test "the ship moment can be cut short" do
    project = @maker.projects.first
    project.ship!(actor: @maker)
    sign_in_as(@maker)
    visit project_path(project)

    assert_selector ".outcome[data-outcome-played]"
    find("body").send_keys(:escape)

    assert_no_selector ".outcome--staged"
    assert_no_selector ".outcome__step--waiting", visible: :all
  end
end
