# frozen_string_literal: true

require "test_helper"

class AgedOutTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user(aged_out: true, username: "bramric")
    sign_in_as @user
  end

  test "the new submission form is closed to them" do
    get new_project_path
    assert_redirected_to projects_path
    assert_match(/over 18/i, flash[:alert])

    assert_no_difference -> { Project.count } do
      post projects_path, params: { project: { title: "A Thing", description: "It does things." } }
    end
  end

  test "what they already had, they can still edit but no longer ship" do
    @user.update!(aged_out: false)
    project = create_project(user: @user)
    @user.update!(aged_out: true)

    patch project_path(project), params: { project: { description: "Now it does more things." } }
    assert_redirected_to project_path(project)

    post ship_project_path(project)

    assert project.reload.draft?
  end
end
