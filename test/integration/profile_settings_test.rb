# frozen_string_literal: true

require "test_helper"

class ProfileSettingsTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user(username: "bramric")
    sign_in_as(@user)
  end

  test "the corner pill carries the coin count" do
    LedgerEntry.grant!(user: @user, kind: :shipped)

    get overview_path

    assert_select ".account__coins", text: /#{@user.coins}/
    assert_select ".account__who[aria-label=?]", "Your page, @bramric."
  end

  test "the corner pill is not a link while there is no name to link to" do
    unnamed = create_user(username: nil)
    sign_in_as(unnamed)

    get overview_path

    assert_select ".account a", count: 0
    assert_select "span.account__who--waiting" do
      assert_select ".account__name", text: unnamed.display_name
      assert_select "img.account__portrait"
    end
  end

  test "a username parameter is ignored, however it arrives" do
    patch profile_settings_path, params: { username: "corr", profile_public: "1" }

    assert_equal "bramric", @user.reload.username
    assert_empty @user.former_usernames
  end

  test "your own page still renders once you have hidden it" do
    patch profile_settings_path, params: { profile_public: "0" }
    get profile_path("bramric")

    assert_response :success
    assert_select "a[href=?]", profile_settings_path
    assert_select "[data-controller=share]", count: 0
  end

  test "hiding it still hides it from everybody else" do
    patch profile_settings_path, params: { profile_public: "0" }
    delete sign_out_path

    get profile_path("bramric")

    assert_response :not_found
  end

  test "the switch goes both ways" do
    patch profile_settings_path, params: { profile_public: "0" }

    assert_not @user.reload.profile_public?

    patch profile_settings_path, params: { profile_public: "1" }

    assert_predicate @user.reload, :profile_public?
  end

  test "signed out, there is no switch to reach" do
    delete sign_out_path

    get profile_settings_path

    assert_redirected_to root_path

    patch profile_settings_path, params: { profile_public: "0" }

    assert_redirected_to root_path
    assert_predicate @user.reload, :profile_public?
  end
end
