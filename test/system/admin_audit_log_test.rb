# frozen_string_literal: true

require "application_system_test_case"

class AdminAuditLogSystemTest < ApplicationSystemTestCase
  test "an admin reads the audit log" do
    admin = create_user(admin: true, name: "Elderbug")
    member = create_user(name: "Quirrel")
    project = create_project(user: member, title: "Silk Loom")
    member.update!(name: "Quirrel the Wanderer")
    AdminAction.record(actor: admin, target: member, action: "user.updated",
                       changes: { "name" => { "from" => "Quirrel", "to" => "Quirrel the Wanderer" } })
    AdminAction.record(actor: admin, target: member, action: "user.suspended", changes: { "reason" => "Alt account." })
    AdminAction.record(actor: admin, target: project, action: "project.revert")
    sign_in_as admin

    visit admin_root_path
    click_on "Audit log"
    assert_text "Suspended a user"
    assert_text "Alt account."
    screenshot "admin_audit_log"
  end
end
