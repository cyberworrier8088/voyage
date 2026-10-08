# frozen_string_literal: true

require "test_helper"

class ReviewLockEditTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user
    @project = create_project(user: @user)
    sign_in_as(@user)
    post ship_project_path(@project)
    assert @project.reload.submitted?
  end

  test "the edit page shows the fields disabled while the project is in review" do
    get edit_project_path(@project)

    assert_response :success
    assert_select ".review-lock", text: /in review/
    assert_select "form.project-form--locked"
    assert_select "#project_title[disabled]"
    assert_select "#project_description[disabled]"
    assert_select "#project_repo_url[disabled]"
    assert_select ".field-note", text: "locked", minimum: 3
    assert_select "button[type=submit]", text: /Save/, count: 0
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/project_edit_locked.html"), response.body)
  end

  test "a save while locked is refused" do
    patch project_path(@project), params: { project: { title: "Changed" } }

    assert_not_equal "Changed", @project.reload.title
  end
end
