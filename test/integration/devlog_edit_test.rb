# frozen_string_literal: true

require "test_helper"

class DevlogEditTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user
    @project = create_project(user: @user, hackatime_names: %w[thing])
    @devlog = create_devlog(@project)
    sign_in_as(@user)
  end

  test "the owner edits a devlog and the page shows when it was edited" do
    get project_path(@project)

    assert_select "a.devlog-edit[href=?]", edit_project_devlog_path(@project, @devlog)
    assert_select ".devlog-edited", count: 0

    get edit_project_devlog_path(@project, @devlog)

    assert_response :success
    assert_select "textarea[name='devlog[body]']", text: @devlog.body

    patch project_devlog_path(@project, @devlog), params: { devlog: { body: "Rewrote the ledger wiring after review, and fixed the streak count." } }

    assert_redirected_to project_path(@project, anchor: "devlog_#{@devlog.id}")
    assert @devlog.reload.edited?
    follow_redirect!

    assert_select ".devlog-edited", text: /Edited/
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/devlog_edited.html"), response.body)
  end

  test "saving without changes leaves the edit time alone" do
    patch project_devlog_path(@project, @devlog), params: { devlog: { body: @devlog.body } }

    assert_not @devlog.reload.edited?
  end

  test "a devlog is locked while its project is in review" do
    post ship_project_path(@project)
    assert @project.reload.submitted?

    get edit_project_devlog_path(@project, @devlog)
    assert_redirected_to project_path(@project)

    patch project_devlog_path(@project, @devlog), params: { devlog: { body: "Changed " * 20 } }

    assert_redirected_to project_path(@project)
    assert_not_equal "Changed " * 20, @devlog.reload.body
  end

  test "someone else cannot edit it" do
    sign_in_as(create_user)

    get edit_project_devlog_path(@project, @devlog)

    assert_response :not_found
  end
end
