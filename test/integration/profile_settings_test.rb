# frozen_string_literal: true

require "test_helper"

class ProfileSettingsTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user(username: "bramric")
    sign_in_as(@user)
  end

  test "a username parameter is ignored, however it arrives" do
    patch profile_settings_path, params: { username: "corr" }

    assert_equal "bramric", @user.reload.username
    assert_empty @user.former_usernames
  end

  test "there is no way to hide the page" do
    get profile_settings_path

    assert_response :success
    assert_select "input[name=profile_public]", count: 0
    assert_select "main", text: /Visibility/, count: 0
  end

  test "signed out, the settings page is unreachable" do
    delete sign_out_path

    get profile_settings_path

    assert_redirected_to root_path
  end
end
