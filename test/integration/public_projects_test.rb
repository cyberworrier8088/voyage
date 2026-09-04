# frozen_string_literal: true

require "test_helper"

class PublicProjectsTest < ActionDispatch::IntegrationTest
  setup do
    @owner = create_user(username: "bramric")
    @project = create_shipped_project(user: @owner)
    @project.approve!(reviewer: create_reviewer, message: "Good.", justification: "Checks out.")
    @project.reload
  end

  test "an approved project renders for a stranger, signed out" do
    get public_project_path("bramric", @project)
    assert_response :success
    assert_includes response.body, @project.title
  end

  test "a pending submission 404s" do
    pending = create_shipped_project(user: @owner)

    get public_project_path("bramric", pending)
    assert_response :not_found
  end

  test "a hidden profile's project 404s like the profile does" do
    @owner.update!(profile_public: false)

    get public_project_path("bramric", @project)
    assert_response :not_found
  end

  test "the owner still sees their own project while hidden" do
    @owner.update!(profile_public: false)
    sign_in_as @owner

    get public_project_path("bramric", @project)
    assert_response :success
  end

  test "a renamed owner's project link redirects permanently" do
    @owner.rename!("oldbram")

    get public_project_path("bramric", @project)
    assert_redirected_to public_project_path("oldbram", @project)
    assert_response :moved_permanently
  end

  test "commenting requires sign-in" do
    post project_comments_path(username: "bramric", project_id: @project.id),
         params: { body: "Neat." }
    assert_redirected_to root_path
  end

  test "a signed-in visitor can comment and the owner can remove it" do
    visitor = create_user(username: "cornifer")
    sign_in_as visitor

    post project_comments_path(username: "bramric", project_id: @project.id),
         params: { body: "Neat build." }
    comment = @project.project_comments.sole
    assert_equal visitor, comment.author

    sign_in_as @owner
    delete project_comment_path(comment, username: "bramric", project_id: @project.id)
    assert_empty @project.project_comments.reload
  end

  test "a stranger cannot remove somebody else's comment" do
    comment = ProjectComment.create!(project: @project, author: create_user(username: "cornifer"),
                                     body: "Neat.")
    sign_in_as create_user(username: "maplebrook")

    delete project_comment_path(comment, username: "bramric", project_id: @project.id)
    assert_response :not_found
    assert comment.reload.persisted?
  end

  test "comments on unapproved projects are refused" do
    pending = create_shipped_project(user: @owner)
    sign_in_as create_user(username: "cornifer")

    post project_comments_path(username: "bramric", project_id: pending.id),
         params: { body: "Sneaky." }
    assert_response :not_found
  end
end
