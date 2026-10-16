# frozen_string_literal: true

require "test_helper"

class ApprovedProjectEditTest < ActionDispatch::IntegrationTest
  setup do
    @project = create_shipped_project
    @project.approve!(reviewer: create_reviewer, message: "Good.", justification: "Checks out.")
    sign_in_as(@project.user)
  end

  test "the owner can edit an approved project and replace its screenshot" do
    get project_path(@project)
    assert_select "a[href='#{edit_project_path(@project)}']", text: "Edit project"

    get edit_project_path(@project)
    assert_response :success
    assert_select "#withdraw_project", count: 0
    assert_select "button[form='withdraw_project']", count: 0

    old_blob = @project.screenshot.blob
    patch project_path(@project), params: { project: { description: "Now with multiplayer and a lobby screen.",
                                                       screenshot: screenshot_upload(as: "new.png") } }
    assert_redirected_to project_path(@project)

    @project.reload
    assert @project.approved?
    assert_equal "Now with multiplayer and a lobby screen.", @project.description
    assert_not_equal old_blob, @project.screenshot.blob
    assert @project.events.where(kind: :edited).exists?

    follow_redirect!
    File.write(Rails.root.join("tmp/screenshots/approved-project-edited.html").tap { |p| p.dirname.mkpath },
               response.body)
  end

  test "a Hackatime link with approved hours cannot be unlinked by the owner" do
    project = create_shipped_project(user: @project.user, hackatime_names: %w[alpha])
    record_ship_hours(project, seconds: 3600)
    reviewer = create_reviewer
    project.approve!(reviewer: reviewer, message: "Good.", justification: nil,
                     hours: project.next_hour_review(reviewer: reviewer))

    patch project_path(project), params: { project: { hackatime_project_names: [] } }

    assert_response :unprocessable_content
    assert_match(/alpha can&#39;t be unlinked/, response.body)
    assert_equal %w[alpha], project.hackatime_links.reload.map(&:hackatime_project_name)
    assert_not project.hackatime_links.sole.destroy
  end

  test "a Hackatime name with a comma or missing from the member's account is refused" do
    user = connected_user
    sign_in_as(user)
    project = create_shipped_project(user: user)
    project.approve!(reviewer: create_reviewer, message: "Good.", justification: nil)
    stub_hackatime_projects([ { name: "alpha", total_seconds: 3600 } ])

    patch project_path(project), params: { project: { hackatime_project_names: [ "alpha,beta" ] } }
    assert_response :unprocessable_content
    assert_match(/cannot contain a comma/, response.body)

    patch project_path(project), params: { project: { hackatime_project_names: [ "gamma" ] } }
    assert_response :unprocessable_content
    assert_match(/no project named gamma/, response.body)
    assert_not_includes project.hackatime_links.reload.map(&:hackatime_project_name), "gamma"

    patch project_path(project), params: { project: { hackatime_project_names: [ "alpha" ] } }
    assert_redirected_to project_path(project)
    assert_equal %w[alpha], project.hackatime_links.reload.map(&:hackatime_project_name)
  end

  test "an approved project still cannot be deleted by its owner" do
    delete project_path(@project)

    assert_redirected_to project_path(@project)
    assert_not @project.reload.deleted?
  end

  test "a project under review shows its fields locked and refuses a save" do
    project = create_shipped_project(user: @project.user)

    get edit_project_path(project)

    assert_response :success
    assert_select ".review-lock"
    assert_select "#project_description[disabled]"

    patch project_path(project), params: { project: { title: "Changed" } }

    assert_redirected_to project_path(project)
    assert_match(/while it's being reviewed/, flash[:alert])
  end
end
