# frozen_string_literal: true

require "test_helper"

class FollowTest < ActiveSupport::TestCase
  test "a user can follow another user once" do
    follower = create_user
    followed = create_user(username: "bramric")

    assert Follow.create(follower: follower, followable: followed).persisted?
    duplicate = Follow.create(follower: follower, followable: followed)
    assert_not duplicate.persisted?
  end

  test "following yourself is refused" do
    user = create_user

    follow = Follow.create(follower: user, followable: user)
    assert_not follow.persisted?
  end

  test "following your own project is refused" do
    project = create_project

    follow = Follow.create(follower: project.user, followable: project)
    assert_not follow.persisted?
  end

  test "a hidden profile cannot be followed" do
    follower = create_user
    hidden = create_user(profile_public: false)

    follow = Follow.create(follower: follower, followable: hidden)
    assert_not follow.persisted?
  end

  test "an unapproved project cannot be followed" do
    project = create_project

    follow = Follow.create(follower: create_user, followable: project)
    assert_not follow.persisted?
  end

  test "an approved project on a visible profile can be followed" do
    project = create_shipped_project(user: create_user(username: "cornifer"))
    project.approve!(reviewer: create_reviewer, message: "Good.", justification: "Checks out.")

    follow = Follow.create(follower: create_user, followable: project.reload)
    assert follow.persisted?
  end

  test "only users and projects are followable" do
    follow = Follow.new(follower: create_user, followable: create_user)
    follow.followable_type = "Devlog"
    assert_not follow.valid?
  end

  test "following? answers for a user and nil" do
    follower = create_user
    followed = create_user(username: "maplebrook")
    Follow.create!(follower: follower, followable: followed)

    assert Follow.following?(follower, followed)
    assert_not Follow.following?(nil, followed)
    assert_not Follow.following?(followed, follower)
  end
end
