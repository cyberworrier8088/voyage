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
