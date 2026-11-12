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

  test "what they already had, they can still edit and ship" do
    @user.update!(aged_out: false)
    edited = create_project(user: @user)
    project = create_project(user: @user)
    @user.update!(aged_out: true)

    patch project_path(edited), params: { project: { description: "Now it does more things." } }
    assert_redirected_to project_path(edited)

    get project_path(project)
    File.write(Rails.root.join("tmp/screenshots/aged_out_ship.html"), response.body)
    assert_not_includes response.body, "Your identity needs to be verified"

    assert project.ship!(actor: @user)
    assert project.reload.submitted?
  end

  test "they can keep logging work on a project they already had" do
    @user.update!(aged_out: false)
    project = create_project(user: @user, hackatime_names: %w[thing])
    @user.update!(aged_out: true)
    project.hackatime_links.first.update!(counted_seconds: 8.hours.to_i)

    assert_difference "Devlog.count", 1 do
      post project_devlogs_path(project),
           params: { devlog: { body: "Finished the last level and fixed the save file getting wiped on quit." } }
    end
    assert_redirected_to project_path(project)
  end

  test "a suspended member still can't ship" do
    project = create_project(user: create_user)
    project.user.update_columns(suspended_at: Time.current)

    assert_not project.ship!(actor: project.user)
    assert project.reload.draft?
  end
end
