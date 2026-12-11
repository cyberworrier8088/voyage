# frozen_string_literal: true

require "test_helper"

class UsernameChangeTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user(username: "bramric")
    sign_in_as(@user)
  end

  test "the settings profile tab shows the current username in an editable field" do
    get settings_path(tab: "profile")

    assert_select "form[action='#{username_path}'] input[name='user[username]'][value=?]", "bramric"
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/username_change_settings.html"), response.body)
  end

  test "changing the username moves the profile and keeps the old link working" do
    patch username_path, params: { user: { username: "quiet-name" } }

    assert_redirected_to settings_path(tab: "profile")
    assert_equal "quiet-name", @user.reload.username
    assert_equal [ "bramric" ], @user.former_usernames.pluck(:username)

    delete sign_out_path
    get profile_path("bramric")

    assert_redirected_to profile_path("quiet-name")
  end

  test "the new name is normalized the same way as at sign-up" do
    patch username_path, params: { user: { username: "  Quiet-Name " } }

    assert_equal "quiet-name", @user.reload.username
  end

  test "a name already taken is refused and the current one is kept" do
    create_user(username: "corr")

    patch username_path, params: { user: { username: "corr" } }

    assert_redirected_to settings_path(tab: "profile")
    assert_equal "bramric", @user.reload.username
    assert_empty @user.former_usernames
  end

  test "a blank name is refused and the profile keeps its username" do
    patch username_path, params: { user: { username: "   " } }

    assert_equal "bramric", @user.reload.username
    assert_empty @user.former_usernames
    assert_match(/can't be blank/, flash[:alert])
  end

  test "a reserved name is refused" do
    patch username_path, params: { user: { username: "admin" } }

    assert_equal "bramric", @user.reload.username
    assert_match(/reserved/, flash[:alert])
  end

  test "a name containing a blocked word is refused" do
    patch username_path, params: { user: { username: "fuckery" } }

    assert_equal "bramric", @user.reload.username
    assert_match(/not allowed/, flash[:alert])
  end

  test "a second rename within three days is refused" do
    patch username_path, params: { user: { username: "quiet-name" } }

    travel 2.days
    patch username_path, params: { user: { username: "third-name" } }

    assert_equal "quiet-name", @user.reload.username
    assert_match(/once every 3 days/, flash[:alert])

    travel 1.day + 1.minute
    patch username_path, params: { user: { username: "third-name" } }

    assert_equal "third-name", @user.reload.username
  end

  test "only the latest old name redirects" do
    patch username_path, params: { user: { username: "quiet-name" } }
    travel 4.days
    patch username_path, params: { user: { username: "third-name" } }

    assert_equal [ "quiet-name" ], @user.former_usernames.pluck(:username)

    delete sign_out_path
    get profile_path("quiet-name")
    assert_redirected_to profile_path("third-name")

    get profile_path("bramric")
    assert_response :not_found
  end

  test "someone else can take an old name, which ends its redirect" do
    patch username_path, params: { user: { username: "quiet-name" } }

    other = create_user(username: "other-person")
    sign_in_as(other)
    patch username_path, params: { user: { username: "bramric" } }

    assert_equal "bramric", other.reload.username
    assert_empty FormerUsername.where(user: @user)

    delete sign_out_path
    get profile_path("bramric")
    assert_response :success
    File.write(Rails.root.join("tmp/screenshots/username_old_name_reclaimed.html"), response.body)
  end
end
