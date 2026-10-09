# frozen_string_literal: true

require "application_system_test_case"

class ShipChecksTest < ApplicationSystemTestCase
  Result = ProjectChecks::Result

  setup do
    @maker = create_user
    @project = create_project(user: @maker, checks_passed: false)
  end

  test "a hard failure disables the ship button and a warning needs a tick" do
    record_check_run(@project, results: [
      Result.failure(:demo_reachable, :hard, "The demo link answered 404 Not Found."),
      Result.failure(:readme_setup, :soft, "The README doesn't say how to install or run the project."),
      Result.pass(:readme_present, :hard)
    ])
    sign_in_as(@maker)

    visit project_path(@project)
    click_on "Ship"
    within("#project_checks") do
      assert_selector "[role=alert]", text: /Demo link loads/
      assert_selector "input[type=checkbox][value=readme_setup][required]"
    end
    assert_selector "#ship-form [type=submit][disabled]"
    screenshot "ship_checks"

    record_check_run(@project, results: [
      Result.failure(:readme_setup, :soft, "The README doesn't say how to install or run the project."),
      Result.pass(:demo_reachable, :hard)
    ])
    visit project_path(@project)
    click_on "Ship"
    within("#project_checks") { assert_no_selector "[role=alert]" }
    assert_selector "#ship-form [type=submit]:not([disabled])"
    screenshot "ship_checks_warning_only"
  end

  test "an unlisted demo video blocks the ship button" do
    record_check_run(@project, results: [
      Result.failure(:demo_video_public, :hard, ProjectChecks::DemoChecks::UNLISTED_VIDEO),
      Result.pass(:demo_reachable, :hard)
    ])
    sign_in_as(@maker)

    visit project_path(@project)
    click_on "Ship"
    within("#project_checks") { assert_selector "[role=alert]", text: /Demo video is public/ }
    assert_selector "#ship-form [type=submit][disabled]"
    screenshot "ship_checks_unlisted_video"
  end

  test "a draft missing links shows a greyed ship button that lists what is missing" do
    project = create_project(user: @maker, repo_url: "", demo_url: "")
    sign_in_as(@maker)

    visit project_path(project)
    assert_selector ".project-ship[aria-disabled=true]"
    assert_no_selector "#ship-blockers", visible: :visible
    find(".project-ship").click
    assert_selector "#ship-blockers", visible: :visible, text: /Add a repository URL/
    assert_selector "#ship-blockers", text: /Add a demo URL/
    assert_no_selector "#ship-form"
    screenshot "ship_blockers"
  end
end
