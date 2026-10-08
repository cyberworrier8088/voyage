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

  test "the profile form is a tab on the settings page, with no way to hide the page" do
    get profile_settings_path

    assert_redirected_to settings_path(tab: "profile")
    follow_redirect!

    assert_select "[role=tab][aria-selected=true]", text: "Profile"
    assert_select "#settings-panel-profile form[action=?]", profile_settings_path
    assert_select "#settings-panel-preferences[hidden] form[action=?]", settings_path
    assert_select "input[name=profile_public]", count: 0
    assert_select "main", text: /Visibility/, count: 0
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/settings_profile_tab.html"), response.body)
  end

  test "saving the bio comes back to the profile tab" do
    patch profile_settings_path, params: { user: { tagline: "Making a thing." } }

    assert_redirected_to settings_path(tab: "profile")
    assert_equal "Making a thing.", @user.reload.tagline
  end

  test "signed out, the settings page is unreachable" do
    delete sign_out_path

    get profile_settings_path

    assert_redirected_to root_path
  end
end
