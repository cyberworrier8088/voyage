# frozen_string_literal: true

require "test_helper"

class ProfileSettingsTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user(username: "bramric", character_name: "Bramric")
    sign_in_as(@user)
  end

  test "the account panel links to your own page" do
    get overview_path

    assert_select "a[href=?]", profile_path("bramric"), text: %r{/u/bramric}
  end

  test "the box is drawn with the rule the server will apply" do
    get overview_path

    assert_select "input[name=username][pattern=?]", Usernames::HTML_PATTERN
    assert_select "input[name=username][maxlength=?]", Usernames::MAX_LENGTH.to_s
  end

  test "renaming keeps the old address pointing at the page" do
    patch profile_settings_path, params: { username: "corr", profile_public: "1" }

    assert_equal "corr", @user.reload.username
    assert_equal [ "bramric" ], @user.former_usernames.pluck(:username)
  end

  test "a name is folded to lowercase on the way in" do
    patch profile_settings_path, params: { username: "CoRR", profile_public: "1" }

    assert_equal "corr", @user.reload.username
  end

  test "a reserved name is refused and says so" do
    patch profile_settings_path, params: { username: "admin", profile_public: "1" }

    assert_equal "bramric", @user.reload.username
    assert_match(/reserved/i, flash[:alert])
  end

  test "a name somebody else is using is refused" do
    create_user(username: "corr")

    patch profile_settings_path, params: { username: "corr", profile_public: "1" }

    assert_equal "bramric", @user.reload.username
    assert flash[:alert].present?
  end

  test "a name somebody else used to use is refused too" do
    create_user(username: "corr").rename!("delwyn")

    patch profile_settings_path, params: { username: "corr", profile_public: "1" }

    assert_equal "bramric", @user.reload.username
  end

  test "switching the page off does not change its name" do
    patch profile_settings_path, params: { username: "bramric", profile_public: "0" }

    assert_not @user.reload.profile_public?
    assert_equal "bramric", @user.username
    assert_empty @user.former_usernames
  end

  test "saving the same name again is not a rename" do
    patch profile_settings_path, params: { username: "bramric", profile_public: "1" }

    assert_empty @user.reload.former_usernames
  end

  test "signed out, there is nothing to rename" do
    delete sign_out_path
    patch profile_settings_path, params: { username: "corr" }

    assert_redirected_to root_path
    assert_equal "bramric", @user.reload.username
  end
end
