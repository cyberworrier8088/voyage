# frozen_string_literal: true

require "test_helper"

class DataExportTest < ActionDispatch::IntegrationTest
  test "a member downloads their own data without credentials or staff notes" do
    member = create_user
    member.update_columns(hackatime_access_token: "secret-token-value")
    project = create_project(user: member)
    devlog = create_devlog(project)
    devlog.update_columns(review_note: "internal reviewer note")
    other = create_user
    create_project(user: other, title: "Someone else's thing")
    sign_in_as(member)

    get settings_path
    assert_select "a[href=?]", export_settings_path

    get export_settings_path
    assert_response :success
    assert_match(/attachment; filename=".*-data-.*\.json"/, response.headers["Content-Disposition"])
    File.write(Rails.root.join("tmp/data_export.json"), response.body)

    data = JSON.parse(response.body)
    assert_equal member.email, data.dig("account", "email")
    assert_equal [ project.id ], data["projects"].map { it["id"] }
    assert_equal [ devlog.id ], data["devlogs"].map { it["id"] }
    assert_no_match(/secret-token-value/, response.body)
    assert_no_match(/internal reviewer note/, response.body)
    assert_no_match(/Someone else's thing/, response.body)
  end

  test "an admin viewing as a member can't download their data" do
    admin = create_user(admin: true)
    member = create_user
    sign_in_as(admin)
    post admin_user_impersonation_path(member)

    get export_settings_path
    assert_redirected_to settings_path
  end

  test "a signed-out visitor is sent to sign in" do
    get export_settings_path
    assert_redirected_to root_path
  end
end
