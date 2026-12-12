# frozen_string_literal: true

require "test_helper"

class AdminProjectEditTrailTest < ActionDispatch::IntegrationTest
  test "an admin's edit to the type and Hackatime links of a submission is on the trail and in the audit log" do
    project = create_shipped_project(project_type: :software, hackatime_names: %w[alpha])
    admin = create_user(admin: true)
    sign_in_as admin

    patch admin_project_path(project), params: {
      project: { project_type: "hardware", hackatime_project_names: %w[alpha beta] }
    }

    assert_redirected_to admin_project_path(project)
    edit = project.events.where(kind: :edited).sole
    assert_equal({ "from" => "software", "to" => "hardware" }, edit.details["project_type"])
    assert_equal({ "from" => "alpha", "to" => "alpha, beta" }, edit.details["hackatime_projects"])

    action = AdminAction.find_by!(actor: admin, target: project, action: "project.updated")
    assert_equal edit.details, action.details

    get admin_audit_log_path
    assert_select "body", text: /alpha → alpha, beta/
    File.write(Rails.root.join("tmp/screenshots/admin_project_edit_trail.html"), response.body)
  end

  test "waiving the hour minimum is on the trail as false to true" do
    project = create_project(hackatime_names: %w[alpha])
    sign_in_as create_user(admin: true)

    patch admin_project_path(project), params: { project: { min_hours_waived: "1", hackatime_project_names: %w[alpha] } }

    edit = project.events.where(kind: :edited).sole
    assert_equal({ "from" => "false", "to" => "true" }, edit.details["min_hours_waived"])

    get admin_audit_log_path
    File.write(Rails.root.join("tmp/screenshots/admin_project_waiver_trail.html"), response.body)
    assert_select "body", text: /false → true/
  end

  test "saving a submission with no changes records nothing" do
    project = create_shipped_project(hackatime_names: %w[alpha])
    sign_in_as create_user(admin: true)

    assert_no_difference -> { AdminAction.count } do
      patch admin_project_path(project), params: { project: { title: project.title, hackatime_project_names: %w[alpha] } }
    end
    assert_not project.events.exists?(kind: :edited)
  end
end
