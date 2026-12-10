# frozen_string_literal: true

require "test_helper"

class DevlogLinksTest < ActionDispatch::IntegrationTest
  setup do
    @owner = create_user(username: "cornifer")
    @project = create_project(user: @owner, title: "Wayward compass", status: :submitted)
    start = 30.days.ago
    rows = Array.new(ProjectsController::DEVLOGS_PER + 5) do |i|
      { project_id: @project.id, user_id: @owner.id, body: "Entry #{i}",
        created_at: start + i.hours, updated_at: start + i.hours }
    end
    Devlog.insert_all!(rows)
    @oldest = @project.devlogs.first
    @newest = @project.devlogs.last
  end

  test "a link to an old devlog opens the page of the project list that holds it" do
    sign_in_as create_user(username: "seeker")

    get devlog_link_path(@oldest)
    assert_redirected_to project_path(@project, page: 2, anchor: "devlog_#{@oldest.id}")
    follow_redirect!
    assert_select "#devlog_#{@oldest.id}"
    File.write(Rails.root.join("tmp/screenshots/devlog_link_oldest.html"), response.body)

    get devlog_link_path(@newest)
    assert_redirected_to project_path(@project, anchor: "devlog_#{@newest.id}")
  end

  test "the owner lands on the public view, where the devlog cards are" do
    sign_in_as @owner

    get devlog_link_path(@oldest)
    assert_redirected_to project_path(@project, view: "public", page: 2, anchor: "devlog_#{@oldest.id}")
    follow_redirect!
    assert_select "#devlog_#{@oldest.id}"
  end

  test "a devlog on a project nobody may see is not found" do
    @owner.update_column(:suspended_at, Time.current)

    get devlog_link_path(@oldest)
    assert_response :not_found

    get devlog_link_path(0)
    assert_response :not_found
  end
end
