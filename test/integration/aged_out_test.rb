# frozen_string_literal: true

require "test_helper"

# Somebody who turned 19 during the round. They finish and ship what they had,
# they spend what they earned, and they start nothing new.
class AgedOutTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user(aged_out: true, username: "bramric", character_name: "Bram")
    sign_in_as @user
  end

  test "the new submission form is closed to them" do
    get new_project_path
    assert_redirected_to projects_path
    assert_match(/aged out/i, flash[:alert])

    assert_no_difference -> { Project.count } do
      post projects_path, params: { project: { title: "A Thing", description: "It does things." } }
    end
  end

  test "the model refuses one even with the controller out of the way" do
    project = Project.new(user: @user, title: "A Thing", description: "It does things.")

    assert_not project.valid?
    assert_match(/aged out/i, project.errors.full_messages.to_sentence)
  end

  test "what they already had, they can still edit and ship" do
    # Made before the birthday, which is the only way one of theirs exists.
    @user.update!(aged_out: false)
    project = create_project(user: @user)
    @user.update!(aged_out: true)

    patch project_path(project), params: { project: { description: "Now it does more things." } }
    assert_redirected_to project_path(project)

    post ship_project_path(project)

    assert project.reload.submitted?
  end

  test "their coins are still theirs to spend" do
    LedgerEntry.grant!(user: @user, kind: :shipped)

    get profile_path(@user.username)
    assert_response :success

    get inventory_path
    assert_response :success
  end

  test "their submissions page says so and offers no way to start one" do
    get projects_path

    assert_response :success
    assert_select "body", text: /aged out/i
    assert_select "a[href=?]", new_project_path, count: 0
  end

  test "somebody who has not aged out is untouched" do
    sign_in_as create_user

    get new_project_path

    assert_response :success
  end
end
