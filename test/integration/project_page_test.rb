# frozen_string_literal: true

require "test_helper"

class ProjectPageTest < ActionDispatch::IntegrationTest
  setup do
    @owner = create_user(username: "bramric")
    @project = create_shipped_project(user: @owner)
    @project.approve!(reviewer: create_reviewer, message: "Good.", justification: "Checks out.")
    @project.reload
  end

  test "an approved project renders for a stranger, signed out" do
    get project_path(@project)
    assert_response :success
    assert_includes response.body, @project.title
  end

  test "a pending submission renders too, without its review state" do
    pending = create_shipped_project(user: @owner)
    create_devlog(pending, body: "Wired the ledger up to the coins page and fixed the streak count.")
    pending.devlogs.sole.update!(status: :rejected, review_note: "Not enough here.")

    get project_path(pending)
    assert_response :success
    assert_select ".devlog-body", text: /Wired the ledger/
    assert_select "main", text: /Not enough here|Rejected|Submitted|Pending/, count: 0
  end

  test "a hidden profile's project 404s like the profile does" do
    @owner.update!(profile_public: false)

    get project_path(@project)
    assert_response :not_found
  end

  test "the owner still sees their own project while hidden" do
    @owner.update!(profile_public: false)
    sign_in_as @owner

    get project_path(@project)
    assert_response :success
  end

  test "the old profile-nested address redirects permanently to the project page" do
    get "/u/bramric/p/#{@project.id}"
    assert_redirected_to project_path(@project)
    assert_response :moved_permanently
  end

  test "the owner gets their own page, a stranger the public one, at the same address" do
    project = create_shipped_project(user: @owner)
    devlog = create_devlog(project)

    sign_in_as @owner
    get project_path(project)
    assert_select ".devlog-card", count: 0
    assert_select "#history"

    sign_in_as create_user(username: "cornifer")
    get project_path(project)
    assert_select "##{dom_id(devlog)}.devlog-card form[action=?]", devlog_comments_path(devlog)
  end

  test "a project nobody can see 404s for a stranger" do
    other = create_project(user: create_user(username: "quiet", profile_public: false))
    sign_in_as create_user(username: "cornifer")

    get project_path(other)
    assert_response :not_found
  end
end
