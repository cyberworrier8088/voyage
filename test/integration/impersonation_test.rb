# frozen_string_literal: true

require "test_helper"

class ImpersonationTest < ActionDispatch::IntegrationTest
  test "an admin views the site as a member, can't change anything, and returns to their own account" do
    admin = create_user(admin: true)
    member = create_user
    sign_in_as(admin)

    assert_difference -> { AdminAction.where(action: "user.impersonated", target: member).count }, 1 do
      post admin_user_impersonation_path(member)
    end
    assert_redirected_to overview_path

    get settings_path
    assert_response :success
    assert_select "[data-testid=impersonation-banner]", text: /Viewing as #{Regexp.escape(member.display_name)}/

    patch settings_path, params: { user: { name: "Changed by admin" } }
    assert_response :redirect
    assert_match(/Nothing can be changed/, flash[:alert])
    assert_not_equal "Changed by admin", member.reload.name

    get admin_root_path
    assert_response :not_found

    delete impersonation_path
    assert_redirected_to admin_user_path(member)

    get admin_root_path
    assert_response :success
    File.write(Rails.root.join("tmp/impersonation_admin_after.html"), response.body)
  end

  test "staff, suspended and own accounts can't be viewed as" do
    admin = create_user(admin: true)
    sign_in_as(admin)

    [ create_user(admin: true), create_reviewer, create_user(suspended_at: Time.current), admin ].each do |target|
      assert_no_difference -> { AdminAction.where(action: "user.impersonated").count } do
        post admin_user_impersonation_path(target)
      end
      assert_redirected_to admin_user_path(target)
    end
  end

  test "a non-admin can't start viewing as someone" do
    sign_in_as(create_user)
    post admin_user_impersonation_path(create_user)
    assert_response :not_found
  end

  test "viewing as a member ends after an hour" do
    admin = create_user(admin: true)
    member = create_user
    sign_in_as(admin)
    post admin_user_impersonation_path(member)

    travel 61.minutes do
      get settings_path
      assert_redirected_to admin_root_path
      assert AdminAction.exists?(action: "user.impersonation_expired", actor: admin, target: member)

      get admin_root_path
      assert_response :success
    end
  end

  test "viewing a member's notifications leaves them unread" do
    member = create_user
    notification = Notification.record!(user: member, kind: :review, title: "Your project was approved", path: "/projects")
    sign_in_as(create_user(admin: true))
    post admin_user_impersonation_path(member)

    get notifications_path
    assert_response :success
    assert_nil notification.reload.read_at
  end

  test "signing out while viewing as a member ends both sessions" do
    sign_in_as(create_user(admin: true))
    post admin_user_impersonation_path(create_user)

    delete sign_out_path
    get admin_root_path
    assert_redirected_to root_path
  end
end
