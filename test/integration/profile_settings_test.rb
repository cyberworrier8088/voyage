# frozen_string_literal: true

require "test_helper"

class ProfileSettingsTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user(username: "bramric", character_name: "Bramric")
    sign_in_as(@user)
  end

  test "the corner pill is a link to your own page, and wears your name" do
    get overview_path

    assert_select ".account a[href=?]", profile_path("bramric") do
      assert_select ".account__name", text: "@bramric"
      assert_select "img.account__portrait"
    end
  end

  # The gap between finishing the way in and AssignUsernameJob landing a name.
  # A link to the map would have been a click that visibly does nothing.
  test "the corner pill is not a link while there is no name to link to" do
    unnamed = create_user(username: nil, character_name: "Cornifer")
    sign_in_as(unnamed)

    get overview_path

    assert_select ".account a", count: 0
    assert_select "span.account__pill--waiting" do
      assert_select ".account__name", text: unnamed.display_name
      assert_select "img.account__portrait"
    end
  end

  test "the form is on the page it changes, and nobody else sees it" do
    get profile_path("bramric")

    assert_select "form[action=?] input[name=username]", profile_settings_path

    delete sign_out_path
    get profile_path("bramric")

    assert_select "form[action=?]", profile_settings_path, count: 0
  end

  test "the box is drawn with the rule the server will apply" do
    get profile_path("bramric")

    assert_select "input[name=username][pattern=?]", Usernames::HTML_PATTERN
    assert_select "input[name=username][maxlength=?]", Usernames::MAX_LENGTH.to_s
  end

  # Otherwise switching it off locks you out of the switch that turns it on.
  test "your own page still renders once you have hidden it" do
    patch profile_settings_path, params: { username: "bramric", profile_public: "0" }
    get profile_path("bramric")

    assert_response :success
    assert_select "input[name=profile_public]"
    # And the card panel is gone with it: that route is a 404 for a hidden
    # page, so the preview would be a broken image.
    assert_select "[data-controller=share]", count: 0
  end

  test "hiding it still hides it from everybody else" do
    patch profile_settings_path, params: { username: "bramric", profile_public: "0" }
    delete sign_out_path

    get profile_path("bramric")

    assert_response :not_found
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
