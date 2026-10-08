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
