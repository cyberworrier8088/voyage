# frozen_string_literal: true

require "test_helper"

class AdminAuditLogTest < ActionDispatch::IntegrationTest
  setup do
    @admin = create_user(admin: true, name: "Elderbug")
    @member = create_user(name: "Quirrel")
  end

  test "an admin sees who did what and filters by person, action and target" do
    other_admin = create_user(admin: true, name: "Myla")
    project = create_project(user: @member, title: "Silk Loom")
    sign_in_as @admin

    post suspend_admin_user_path(@member), params: { reason: "Alt account." }
    post unsuspend_admin_user_path(@member)
    AdminAction.record(actor: other_admin, target: project, action: "project.release")

    get admin_audit_log_path
    assert_response :success
    assert_select ".audit-row", 3
    assert_select ".audit-row", text: /Suspended a user.*Alt account\./m
    assert_select ".audit-row a[href=?]", admin_project_path(project), text: "Silk Loom"

    get admin_audit_log_path(actor_id: other_admin.id)
    assert_select ".audit-row", 1

    get admin_audit_log_path(group: "user")
    assert_select ".audit-row", 2

    get admin_audit_log_path(target_type: "User", target_id: @member.id)
    assert_select ".audit-row", 2
    assert_select ".audit-row", text: /Release/, count: 0
    File.write(Rails.root.join("tmp/screenshots/admin_audit_log.html"), response.body)
  end

  test "the user page lists what staff did to that person and links to the full log" do
    sign_in_as @admin
    post suspend_admin_user_path(@member), params: { reason: "Alt account." }

    get admin_user_path(@member)
    assert_select ".audit-row", text: /Suspended a user/
    assert_select "a[href=?]", admin_audit_log_path(target_type: "User", target_id: @member.id)
  end

  test "reviewers and members can't open the log" do
    [ create_reviewer, @member ].each do |user|
      sign_in_as user
      get admin_audit_log_path
      assert_response :not_found
    end
  end
end
