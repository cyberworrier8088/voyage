# frozen_string_literal: true

require "test_helper"

class FollowTest < ActiveSupport::TestCase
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
end
