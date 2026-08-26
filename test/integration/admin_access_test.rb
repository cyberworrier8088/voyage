# frozen_string_literal: true

require "test_helper"

class AdminAccessTest < ActionDispatch::IntegrationTest
  # Enumerated rather than spot-checked: a new admin route that forgets to
  # inherit Admin::BaseController should fail this.
  def admin_requests(user, project)
    [
      [ :get, admin_root_path ],
      [ :get, admin_config_path ],
      [ :get, admin_users_path ],
      [ :get, admin_user_path(user) ],
      [ :get, edit_admin_user_path(user) ],
      [ :patch, admin_user_path(user), { user: { name: "Hacked" } } ],
      [ :get, admin_projects_path ],
      [ :get, admin_project_path(project) ],
      [ :get, edit_admin_project_path(project) ],
      [ :patch, admin_project_path(project), { project: { title: "Hacked" } } ],
      [ :delete, admin_project_path(project) ],
      [ :post, restore_admin_project_path(project) ],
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

  # The delete button posts to `destroy` because that is the verb REST has for it.
  # What it must not do is destroy anything.
  test "the admin delete button takes a submission down without removing it" do
    admin = create_user(admin: true)
    project = create_project
    sign_in_as(admin)

    assert_no_difference "Project.including_deleted.count" do
      delete admin_project_path(project)
    end

    assert_redirected_to admin_projects_path
    assert project.reload.deleted?

    # Still listed for an admin, and gone for its owner.
    get admin_projects_path
    assert_response :success
    assert_select "a[href=?]", admin_project_path(project)

    sign_in_as(project.user)
    get project_path(project)
    assert_response :not_found
  end

  test "an admin can put a taken-down submission back" do
    admin = create_user(admin: true)
    project = create_project
    project.delete_by!(actor: admin)
    sign_in_as(admin)

    post restore_admin_project_path(project)

    assert_redirected_to admin_project_path(project)
    assert_not project.reload.deleted?
  end

  # Refused at the model, so this is really asking whether the controller says
  # which rule refused rather than reporting a generic failure.
  test "an approved submission survives the delete button" do
    admin = create_user(admin: true)
    project = create_shipped_project
    project.approve!(reviewer: admin, message: "Good.", justification: nil)
    sign_in_as(admin)

    delete admin_project_path(project)

    assert_not project.reload.deleted?
    assert_match(/approved submission cannot be deleted/i, flash[:alert])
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
      user: { name: "Renamed", slack_id: "U777", hackatime_start_on: "2026-07-01" }
    }

    assert_redirected_to admin_user_path(user)
    user.reload

    assert_equal "Renamed", user.name
    assert_equal "U777", user.slack_id
    assert_equal Date.new(2026, 7, 1), user.hackatime_start_on
  end

  test "an ordinary admin cannot hand out roles" do
    user = create_user
    sign_in_as(create_user(admin: true))

    patch admin_user_path(user), params: { user: { name: "Renamed", role: "admin" } }
    follow_redirect!

    assert user.reload.role_participant?, "the role parameter must be dropped, not applied"
    assert_equal "Renamed", user.name, "and the rest of the form must still save"
    assert_select "body", text: /Only a super admin can change someone.s role/
  end

  test "error reports answer to a super admin and not to an ordinary admin" do
    ErrorReport.record(source: "Test", message: "something broke")
    assert ErrorReport.open.any?

    sign_in_as(create_user(admin: true))
    get admin_error_reports_path
    assert_response :redirect, "an ordinary admin is bounced off the error board"

    sign_in_as(create_user(role: :super_admin))
    get admin_error_reports_path
    assert_response :success
    assert_select "body", text: /something broke/
  end

  test "suspending a user stamps the account and lifts cleanly" do
    user = create_user
    sign_in_as(create_user(admin: true))

    post suspend_admin_user_path(user)
    assert user.reload.suspended?
    follow_redirect!

    post unsuspend_admin_user_path(user)
    assert_not user.reload.suspended?
  end

  test "a super admin can appoint a reviewer" do
    user = create_user
    sign_in_as(create_user(role: :super_admin))

    patch admin_user_path(user), params: { user: { role: "reviewer" } }

    assert user.reload.role_reviewer?
    assert user.can_review?
    assert_not user.admin?, "a reviewer is not an admin"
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

  test "the last super admin is told why the demotion did not take" do
    boss = create_user(role: :super_admin)
    sign_in_as(boss)

    patch admin_user_path(boss), params: { user: { role: "participant" } }
    follow_redirect!

    assert_select "body", text: /cannot demote the last super admin/
  end

  test "the last super admin cannot demote themselves" do
    boss = create_user(role: :super_admin)
    sign_in_as(boss)

    patch admin_user_path(boss), params: { user: { role: "participant" } }

    assert boss.reload.super_admin?,
           "demoting the last super admin locks the power to appoint out of the program"
  end

  test "a super admin can be demoted when another super admin remains" do
    other = create_user(role: :super_admin)
    sign_in_as(create_user(role: :super_admin))

    patch admin_user_path(other), params: { user: { role: "admin" } }

    assert other.reload.role_admin?
    assert_not other.super_admin?
  end

  test "an admin can change which Hackatime projects a submission counts" do
    project = create_shipped_project
    project.hackatime_links.create!(hackatime_project_name: "old-name", counted_seconds: 3_600)
    sign_in_as create_user(admin: true)

    patch admin_project_path(project), params: {
      project: { hackatime_project_names: [ "new-name" ] }
    }

    assert_redirected_to admin_project_path(project)
    assert_equal [ "new-name" ], project.hackatime_links.reload.map(&:hackatime_project_name)
  end

  test "the admin edit page shows the links already on a submission" do
    project = create_shipped_project
    project.hackatime_links.create!(hackatime_project_name: "wayward-compass", counted_seconds: 60)
    sign_in_as create_user(admin: true)

    get edit_admin_project_path(project)
    assert_response :success
    assert_select "input[value=?]", "wayward-compass"
  end

  # --- The way in ------------------------------------------------------------

  test "the overview links to every staff page an admin can open" do
    sign_in_as create_user(admin: true)

    get admin_root_path

    assert_response :success
    [ admin_users_path, admin_projects_path, review_root_path ].each do |path|
      assert_select "a[href=?]", path
    end
    # The error board is super-admin only, and a card that bounces is worse
    # than no card: a plain admin gets the count on the overview, not a door.
    assert_select "a[href=?]", admin_error_reports_path, count: 0

    sign_in_as create_user(role: :super_admin)
    get admin_root_path
    assert_select "a[href=?]", admin_error_reports_path
  end

  test "the sidebar is the same column inside the admin area as outside it" do
    sign_in_as create_user(admin: true)

    get overview_path
    outside = css_select(".sidebar nav a").map { |a| a["href"] }

    get admin_root_path
    inside = css_select(".sidebar nav a").map { |a| a["href"] }

    assert_equal outside, inside
  end

  test "every page in the panel carries the way back, and the overview does not" do
    project = create_shipped_project
    sign_in_as create_user(admin: true)

    [ admin_users_path, admin_projects_path, admin_project_path(project),
      review_root_path, review_project_path(project) ].each do |path|
      get path
      assert_select "a[href=?]", admin_root_path, text: /Back to the admin panel/,
                    message: "no way back from #{path}"
    end

    # The error board answers to super admins only; it still carries the way
    # back for whoever may read it.
    sign_in_as create_user(role: :super_admin)
    get admin_error_reports_path
    assert_select "a[href=?]", admin_root_path, text: /Back to the admin panel/

    sign_in_as create_user(admin: true)
    get admin_root_path
    assert_select "main a[href=?]", admin_root_path, count: 0
  end

  test "the settings live on the config page and save back to it" do
    sign_in_as create_user(admin: true)

    get admin_config_path
    assert_response :success
    assert_select "form[action=?]", admin_settings_path
    assert_select "form[action=?]", lock_admin_settings_path
    assert_select "body", text: /Submissions open/
    assert_select "body", text: /Hackatime period/
    assert_select "body", text: /Patch notes/

    patch admin_settings_path, params: { setting: { patch_notes: "Round two is live." } }
    assert_redirected_to admin_config_path

    # And off the overview, which is figures rather than forms.
    get admin_root_path
    assert_select "form[action=?]", admin_settings_path, count: 0
  end

  # --- What an admin may and may not set -------------------------------------

  test "an admin cannot edit a verification status, even by posting one" do
    user = create_user(verification_status: "verified")
    sign_in_as create_user(admin: true)

    get edit_admin_user_path(user)
    assert_select "input[name=?]", "user[verification_status]", count: 0
    assert_select "select[name=?]", "user[verification_status]", count: 0

    patch admin_user_path(user), params: { user: { verification_status: "rejected" } }

    assert_equal "verified", user.reload.verification_status
  end

  test "an admin can age somebody out, and it is written down" do
    user = create_user
    admin = create_user(admin: true)
    sign_in_as admin

    patch admin_user_path(user), params: { user: { aged_out: "1" } }

    assert user.reload.aged_out?
    entry = AdminAction.newest_first.first
    assert_equal admin, entry.actor
    assert_includes entry.details.keys, "aged_out"
  end

  # Both layouts take their column from the same helper, so this is what says
  # they still do. `page-column` is the part that matters: it is what the
  # stylesheet pads out of the fixed sidebar's way below 74rem, and the panel
  # spent a while without it, sitting under the sidebar links.
  test "the panel sits in the same page column as the rest of the app" do
    sign_in_as create_user(admin: true)

    # A page with an ordinary column, not the full-bleed overview.
    get projects_path
    outside = column_classes

    get admin_root_path
    inside = column_classes

    assert_includes inside, "page-column"
    # Only the width differs, and it differs on purpose: the panel is tables.
    assert_equal outside.grep_v(/\Amax-w-/), inside.grep_v(/\Amax-w-/)
  end

  def column_classes = css_select("main").sole["class"].split.sort
end
