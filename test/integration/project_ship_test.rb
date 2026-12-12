# frozen_string_literal: true

require "test_helper"

class ProjectShipTest < ActionDispatch::IntegrationTest
  test "a project with Hackatime links can't ship while the owner's token is expired or removed" do
    expired = connected_user(hackatime_token_expires_at: 1.minute.ago)
    removed = create_user
    [ expired, removed ].each do |user|
      project = create_project(user: user)
      sign_in_as(user)

      post ship_project_path(project), params: { project: { used_tutorial: "false" } }

      assert project.reload.draft?
      assert_match(/Reconnect Hackatime before shipping/, flash[:alert])
    end
  end

  test "a project under the minimum tracked hours can't ship" do
    user = connected_user
    project = create_project(user: user)
    project.hackatime_links.first.update!(counted_seconds: (Project::MIN_SHIP_HOURS * 3600) - 60)
    sign_in_as(user)

    post ship_project_path(project), params: { project: { used_tutorial: "false" } }

    assert project.reload.draft?
    assert_match(/at least 3 tracked hours/, flash[:alert])
    File.write(Rails.root.join("tmp/ship_minimum_hours_alert.txt"), flash[:alert])

    get project_path(project)
    assert_select ".project-links-wanted", text: /Needs 3 tracked hours before you can ship/
    assert_select "a.project-ship[href='#ship']", count: 0
  end

  test "an admin can waive the minimum tracked hours so the owner can ship" do
    user = connected_user
    project = create_project(user: user)
    project.hackatime_links.first.update!(counted_seconds: 3600)
    names = project.hackatime_links.map(&:hackatime_project_name)

    sign_in_as(user)
    patch project_path(project), params: { project: { min_hours_waived: "1", hackatime_project_names: names } }
    assert_not project.reload.min_hours_waived?

    sign_in_as(create_user(role: :admin))
    patch admin_project_path(project), params: { project: { min_hours_waived: "1", hackatime_project_names: names } }
    assert project.reload.min_hours_waived?
    assert_equal names, project.hackatime_links.map(&:hackatime_project_name)
    assert AdminAction.exists?(target: project, action: "project.updated")

    get admin_project_path(project)
    assert_select "dd", text: /Waived/

    sign_in_as(user)
    get project_path(project)
    assert_select ".project-links-wanted", text: /tracked hours/, count: 0
    assert_select "a.project-ship[href='#ship']"

    post ship_project_path(project), params: { project: { used_tutorial: "false" } }
    assert project.reload.submitted?, flash[:alert]
    File.write(Rails.root.join("tmp/ship_minimum_hours_waived.txt"), flash[:notice])
  end

  test "the ship form needs an answer to the tutorial question" do
    user = connected_user
    project = create_project(user: user, tutorial_links: [ "https://example.com/old-guide" ])
    sign_in_as(user)

    post ship_project_path(project)
    assert project.reload.draft?
    assert_equal "Tell us whether you used a tutorial or guide.", flash[:alert]

    post ship_project_path(project), params: { project: { used_tutorial: "true" } }
    assert project.reload.draft?
    assert_equal "Add a link to the tutorial or guide you used.", flash[:alert]

    post ship_project_path(project), params: { project: { used_tutorial: "false" } }
    assert project.reload.submitted?
    assert_empty project.tutorial_links
  end

  test "a failed save shows field errors inline without a toast, but keeps the toast for errors with no field" do
    user = connected_user
    project = create_project(user: user)
    sign_in_as(user)

    patch project_path(project), params: { project: { title: "" } }
    assert_response :unprocessable_content
    assert_select "#project_title_error", text: "Can't be blank"
    assert_select ".toast-stack", count: 0

    patch project_path(project), params: { project: { project_type: "spaceship" } }
    assert_response :unprocessable_content
    assert_select ".toast-stack", text: /Project type/
    File.write(Rails.root.join("tmp/screenshots/project-ship/edit_error.html").tap { |path| FileUtils.mkdir_p(path.dirname) },
               response.body)
  end

  test "an empty devlog shows one error sentence" do
    user = connected_user
    project = create_project(user: user, hackatime_names: %w[thing])
    project.hackatime_links.first.update!(counted_seconds: 8.hours.to_i)
    sign_in_as(user)

    post project_devlogs_path(project), params: { devlog: { body: "" } }

    assert_response :unprocessable_content
    assert_select "#devlog_body_error", text: "Is empty. Try writing a bit about what you completed!"
  end
end
