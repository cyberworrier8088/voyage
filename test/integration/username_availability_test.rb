# frozen_string_literal: true

require "test_helper"

class UsernameAvailabilityTest < ActionDispatch::IntegrationTest
  test "a visitor can check a username before signing in" do
    create_user(username: "orpheus")

    get username_availability_path(name: "  Orpheus ")
    assert_response :success
    assert_equal({ "name" => "orpheus", "status" => "taken" }, response.parsed_body)

    get username_availability_path(name: "settings")
    assert_equal "reserved", response.parsed_body["status"]

    get username_availability_path(name: "-no")
    assert_equal "invalid", response.parsed_body["status"]

    get username_availability_path(name: "F_U-CK")
    assert_equal "profane", response.parsed_body["status"]

    get username_availability_path(name: "somebody-new")
    assert_equal "available", response.parsed_body["status"]

    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/username_availability.json"), response.body)
  end

  test "a member's own username reads as available to them" do
    member = create_user(username: "myself")
    sign_in_as(member)

    get username_availability_path(name: "myself")
    assert_equal "available", response.parsed_body["status"]
  end

  test "losing the username between the cookie and sign-in keeps the other answers and says so" do
    post start_onboarding_path, params: { email: "late@example.com" }
    patch onboarding_skip_path, params: { user: { username: "contested" } }
    follow_redirect!

    create_user(username: "contested")

    OmniAuth.config.mock_auth[:hack_club] = hack_club_auth_hash(uid: "late-uid", email: "late@example.com", name: "Late")
    get "/auth/hack_club/callback"
    assert_redirected_to onboarding_skip_path
    assert_match "@contested isn't available any more", flash[:alert]

    user = User.find_by!(email: "late@example.com")
    assert_nil user.username
    assert user.portrait.present?
    assert user.guild.present?

    follow_redirect!
    assert_select "input[name='user[username]']"
    assert_select "input[name='user[username]'][value=?]", "contested", count: 0
  end
end
