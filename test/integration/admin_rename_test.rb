# frozen_string_literal: true

require "test_helper"

class AdminRenameTest < ActionDispatch::IntegrationTest
  setup do
    @admin = create_user(admin: true)
    @user = create_user(username: "bramric", character_name: "Bramric")
    sign_in_as(@admin)
  end

  # A public page belonging to a minor has to be fixable without a console.
  test "an admin can rename somebody" do
    patch admin_user_path(@user), params: { user: { username: "quiet-name" } }

    assert_equal "quiet-name", @user.reload.username
  end

  test "a forced rename keeps the old address working, like any other" do
    patch admin_user_path(@user), params: { user: { username: "quiet-name" } }

    assert_equal [ "bramric" ], @user.reload.former_usernames.pluck(:username)

    delete sign_out_path
    get profile_path("bramric")

    assert_redirected_to profile_path("quiet-name")
  end

  test "an admin can take a page down entirely" do
    patch admin_user_path(@user), params: { user: { profile_public: "0" } }

    assert_not @user.reload.profile_public?
  end

  # The person it happened to should be able to see a record of it.
  test "both are written to the paper trail" do
    patch admin_user_path(@user), params: { user: { username: "quiet-name", profile_public: "0" } }

    changes = AdminAction.where(target: @user, action: "user.updated").last.details

    assert_equal %w[bramric quiet-name], [ changes["username"]["from"], changes["username"]["to"] ]
    assert_equal "false", changes["profile_public"]["to"]
  end

  test "a rename to a name that is taken is refused rather than swallowed" do
    create_user(username: "corr")

    patch admin_user_path(@user), params: { user: { username: "corr" } }

    assert_response :unprocessable_content
    assert_equal "bramric", @user.reload.username
  end

  test "a participant cannot rename anybody but themselves" do
    delete sign_out_path
    sign_in_as(@user)

    patch admin_user_path(@admin), params: { user: { username: "stolen" } }

    assert_response :not_found
    assert_nil @admin.reload.username
  end
end
