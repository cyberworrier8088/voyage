# frozen_string_literal: true

require "test_helper"

class AdminProjectFiltersTest < ActionDispatch::IntegrationTest
  test "an admin narrows submissions to failed fraud checks, held payouts, flags or deletions" do
    admin = create_user(admin: true)
    failed = create_project(title: "Failed Check")
    failed.update_columns(integrity_status: Project.integrity_statuses[:failed], integrity_reason: "Copied repo")
    held = create_project(title: "Held Payout")
    held.update_columns(status: Project.statuses[:approved], released_at: nil)
    flagged = create_shipped_project(title: "Flagged One")
    flagged.update_columns(flagged_at: Time.current)
    deleted = create_project(title: "Taken Down")
    deleted.update_columns(deleted_at: Time.current)
    create_project(title: "Plain Draft")
    sign_in_as admin

    {
      "integrity_failed" => [ "Failed Check" ],
      "payout_held" => [ "Held Payout" ],
      "flagged" => [ "Flagged One" ],
      "deleted" => [ "Taken Down" ]
    }.each do |filter, titles|
      get admin_projects_path(filter: filter, view: "list")
      assert_response :success
      shown = css_select("span.font-display").map { it.text.strip }
      assert_equal titles, shown & [ "Failed Check", "Held Payout", "Flagged One", "Taken Down", "Plain Draft" ],
                   "filter #{filter}"
    end

    get admin_root_path
    assert_select "a[href=?]", admin_projects_path(filter: "integrity_failed"), text: /1/
    assert_select "a[href=?]", admin_projects_path(filter: "payout_held"), text: /1/
    assert_select "a[href=?]", admin_projects_path(filter: "flagged"), text: /1/
    File.write(Rails.root.join("tmp/screenshots/admin_needs_attention.html"), response.body)
  end

  test "an admin hides practice projects still using the default title and description" do
    admin = create_user(admin: true)
    create_project(tutorial: true, hackatime_names: [], **Project::TUTORIAL_FIELDS)
    create_project(tutorial: true, hackatime_names: [], title: Project::TUTORIAL_FIELDS[:title],
                   description: "A practice project for the tutorial. It's never reviewed.")
    create_project(tutorial: true, title: "Renamed Practice", description: Project::TUTORIAL_FIELDS[:description],
                   hackatime_names: [])
    create_project(title: "Real One")
    sign_in_as admin

    get admin_projects_path(view: "list")
    shown = css_select("span.font-display").map { it.text.strip }
    assert_includes shown, Project::TUTORIAL_FIELDS[:title]

    get admin_projects_path(view: "list", hide_practice: "1")
    assert_response :success
    shown = css_select("span.font-display").map { it.text.strip }
    assert_equal [ "Real One", "Renamed Practice" ],
                 (shown & [ "Real One", "Renamed Practice", Project::TUTORIAL_FIELDS[:title] ]).sort
    assert_select "input[type=checkbox][name=hide_practice][checked]"
    File.write(Rails.root.join("tmp/screenshots/admin_hide_practice.html"), response.body)
  end
end
