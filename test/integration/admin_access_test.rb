# frozen_string_literal: true

require "test_helper"

class AdminAccessTest < ActionDispatch::IntegrationTest
  # Enumerated rather than spot-checked: a new admin route that forgets to
  # inherit Admin::BaseController should fail this.
  def admin_requests(user, project)
    [
      [ :get, admin_root_path ],
      [ :get, admin_users_path ],
      [ :get, admin_user_path(user) ],
      [ :get, edit_admin_user_path(user) ],
      [ :patch, admin_user_path(user), { user: { name: "Hacked" } } ],
      [ :get, admin_projects_path ],
      [ :get, admin_project_path(project) ],
      [ :get, edit_admin_project_path(project) ],
      [ :patch, admin_project_path(project), { project: { title: "Hacked" } } ],
      [ :delete, admin_project_path(project) ],
      [ :patch, admin_settings_path, { setting: { default_hackatime_start_on: "2026-01-01" } } ],
      [ :post, lock_admin_settings_path ],
      [ :post, unlock_admin_settings_path ]
    ]
  end

  test "every admin route 404s for a signed-out visitor" do
    victim = create_user
    project = create_project(user: victim)

    admin_requests(victim, project).each do |verb, path, params|
      public_send(verb, path, params: params)
      assert_response :redirect, "#{verb.upcase} #{path} should have bounced a signed-out visitor"
      assert_redirected_to root_path
    end

    assert_equal "A Thing", project.reload.title
  end

  test "every admin route 404s for a signed-in non-admin" do
    victim = create_user
    project = create_project(user: victim)
    sign_in_as(create_user(admin: false))

    admin_requests(victim, project).each do |verb, path, params|
      public_send(verb, path, params: params)
      assert_response :not_found, "#{verb.upcase} #{path} was reachable by a non-admin"
    end

    assert_equal "A Thing", project.reload.title
    assert_not_equal "Hacked", victim.reload.name
  end

  test "an admin reaches the panel" do
    sign_in_as(create_user(admin: true))

    get admin_root_path

    assert_response :success

    get admin_users_path

    assert_response :success

    get admin_projects_path

    assert_response :success
  end

  test "a non-admin cannot see or edit another user's submission" do
    stranger = create_project
    sign_in_as(create_user)

    get project_path(stranger)

    assert_response :not_found

    patch project_path(stranger), params: { project: { title: "Stolen" } }

    assert_response :not_found
    assert_equal "A Thing", stranger.reload.title
  end

  test "an admin can edit a user, including the counting start date" do
    user = create_user
    sign_in_as(create_user(admin: true))

    patch admin_user_path(user), params: {
      user: { name: "Renamed", slack_id: "U777", hackatime_start_on: "2026-07-01", admin: "1" }
    }

    assert_redirected_to admin_user_path(user)
    user.reload

    assert_equal "Renamed", user.name
    assert_equal "U777", user.slack_id
    assert_equal Date.new(2026, 7, 1), user.hackatime_start_on
    assert user.admin?
  end

  test "clearing the start date returns the user to the program default" do
    Setting.current.update!(default_hackatime_start_on: Date.new(2026, 1, 1))
    user = create_user(hackatime_start_on: Date.new(2026, 7, 1))
    sign_in_as(create_user(admin: true))

    patch admin_user_path(user), params: { user: { hackatime_start_on: "" } }
    user.reload

    assert_nil user.hackatime_start_on
    assert_equal Date.new(2026, 1, 1), user.counting_start_on
  end

  test "a partial update leaves the start date override alone" do
    user = create_user(hackatime_start_on: Date.new(2026, 7, 1))
    sign_in_as(create_user(admin: true))

    patch admin_user_path(user), params: { user: { name: "Renamed" } }

    assert_equal Date.new(2026, 7, 1), user.reload.hackatime_start_on,
                 "an update that never mentions the start date must not clear it"
  end

  test "the last admin is told why the demotion did not take" do
    admin = create_user(admin: true)
    sign_in_as(admin)

    patch admin_user_path(admin), params: { user: { admin: "0" } }
    follow_redirect!

    assert_select "body", text: /cannot remove the last admin/
  end

  test "the last admin cannot demote themselves" do
    admin = create_user(admin: true)
    sign_in_as(admin)

    patch admin_user_path(admin), params: { user: { admin: "0" } }

    assert admin.reload.admin?, "the only admin must not be able to lock everyone out"
  end

  test "an admin can be demoted when another admin remains" do
    other = create_user(admin: true)
    sign_in_as(create_user(admin: true))

    patch admin_user_path(other), params: { user: { admin: "0" } }

    assert_not other.reload.admin?
  end
end
