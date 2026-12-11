# frozen_string_literal: true

require "test_helper"

class AdminRenameTest < ActionDispatch::IntegrationTest
  setup do
    @admin = create_user(admin: true)
    @user = create_user(username: "bramric")
    sign_in_as(@admin)
  end

  test "a forced rename keeps the old address working, like any other" do
    patch admin_user_path(@user), params: { user: { username: "quiet-name" } }

    assert_equal [ "bramric" ], @user.reload.former_usernames.pluck(:username)

    delete sign_out_path
    get profile_path("bramric")

    assert_redirected_to profile_path("quiet-name")
  end

  test "a rename is written to the paper trail" do
    patch admin_user_path(@user), params: { user: { username: "quiet-name" } }

    changes = AdminAction.where(target: @user, action: "user.updated").last.details

    assert_equal %w[bramric quiet-name], [ changes["username"]["from"], changes["username"]["to"] ]
  end

  test "renaming back to an earlier name and away again works" do
    patch admin_user_path(@user), params: { user: { username: "quiet-name" } }
    patch admin_user_path(@user), params: { user: { username: "bramric" } }
    patch admin_user_path(@user), params: { user: { username: "quiet-name" } }

    assert_equal "quiet-name", @user.reload.username
    assert_equal %w[bramric], @user.former_usernames.pluck(:username)
  end

  test "a forced rename skips the member's three-day wait and doesn't start one" do
    @user.rename!("quiet-name")
    member_renamed_at = @user.reload.username_changed_at

    travel 1.hour
    patch admin_user_path(@user), params: { user: { username: "third-name" } }

    assert_equal "third-name", @user.reload.username
    assert_equal member_renamed_at, @user.username_changed_at
  end

  test "a rename to a name that is taken is refused rather than swallowed" do
    create_user(username: "corr")

    patch admin_user_path(@user), params: { user: { username: "corr" } }

    assert_response :unprocessable_content
    assert_equal "bramric", @user.reload.username
  end
end
