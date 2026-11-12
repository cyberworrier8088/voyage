# frozen_string_literal: true

require "test_helper"

# Ways sign-in and "view as" could go wrong: a suspended member signing in and being welcomed, an admin viewing as
# a member linking their own Lapse login to that member, a suspended admin keeping "view as" open, ending "view as"
# leaving no audit row, a background status poll becoming the page you land on after sign-in, and an aged-out
# member being paid for the walkthrough.
class AuthIntegrityTest < ActionDispatch::IntegrationTest
  test "a suspended member can't sign in" do
    member = create_user(suspended_at: Time.current)
    sign_in_as(member)

    assert_match(/suspended/, flash[:alert])
    get settings_path
    assert_redirected_to root_path
    assert_nil session[:user_id]
  end

  test "an admin viewing as a member can't link a Lapse account to them, and ending it is audited" do
    admin = create_user(admin: true)
    member = create_user
    sign_in_as(admin)
    post admin_user_impersonation_path(member)

    OmniAuth.config.mock_auth[:lapse] = lapse_auth_hash(uid: "lp_admin", token: "admin_token")
    get "/auth/lapse/callback"
    assert_nil member.reload.lapse_user_id

    assert_difference -> { AdminAction.where(action: "user.impersonation_stopped", target: member).count }, 1 do
      delete impersonation_path
    end
  end

  test "view as ends when the admin is suspended" do
    admin = create_user(admin: true)
    member = create_user
    sign_in_as(admin)
    post admin_user_impersonation_path(member)

    admin.suspend!(reason: "test")
    get settings_path
    assert_match(/timed out|suspended/, flash[:alert].to_s)
    get settings_path
    assert_redirected_to root_path
  end

  test "a background status poll while signed out isn't where sign-in lands" do
    member = create_user
    get hackatime_status_path, headers: { "Accept" => "application/json" }
    get hackatime_status_path, xhr: true

    sign_in_as(member)
    assert_not_equal hackatime_status_path, path
  end

  test "connecting a Hackatime account another member already linked says so instead of erroring" do
    create_user(hackatime_user_id: "42")
    member = create_user
    sign_in_as(member)

    OmniAuth.config.mock_auth[:hackatime] = hackatime_auth_hash(uid: "42")
    get "/auth/hackatime/callback"

    assert_response :unprocessable_content
    assert_includes response.body, "already linked to another Voyage account"
    assert_nil member.reload.hackatime_user_id
    File.write(Rails.root.join("tmp/screenshots/hackatime_already_linked.html"), response.body)
  end

  test "an aged-out member isn't paid for the walkthrough" do
    member = create_user(aged_out: true)
    sign_in_as(member)

    post tour_path, params: { key: "walkthrough" }
    assert_response :no_content
    assert_equal 0, LedgerEntry.where(user: member, kind: :onboarding_completed).count
  end
end
