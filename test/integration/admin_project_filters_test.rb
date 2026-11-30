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
end
