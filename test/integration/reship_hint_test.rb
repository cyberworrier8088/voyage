# frozen_string_literal: true

require "test_helper"

# Hint text on a reship: the shipper is nudged to explain what changed, and
# the reviewer is reminded to look for that explanation in the justification.
class ReshipHintTest < ActionDispatch::IntegrationTest
  test "a first-time ship gets no reship hint" do
    project = create_project(project_type: nil, platforms: [])
    sign_in_as(project.user)

    get project_path(project)

    assert_select "#ship", text: /reviewers won't know what changed/i, count: 0
  end

  test "a reship with no update since the rejection is hinted to post one" do
    project = create_shipped_project
    project.reject!(reviewer: create_reviewer, reason: "Not yet.")
    sign_in_as(project.user)

    get project_path(project)

    assert_select "#ship", text: /reviewers won't know what changed/i
    assert_select "#ship a[href='#devlogs']", text: "Post an update"
  end

  test "a reship with an update posted since the rejection gets no hint" do
    project = create_shipped_project
    project.reject!(reviewer: create_reviewer, reason: "Not yet.")
    create_devlog(project)
    sign_in_as(project.user)

    get project_path(project)

    assert_select "#ship", text: /reviewers won't know what changed/i, count: 0
  end

  test "a reviewer sees no reship reminder on a project's first ship" do
    project = create_shipped_project
    sign_in_as create_reviewer

    get review_project_path(project, review_kind: "approve")

    assert_select "p", text: /say what changed since the last ship/i, count: 0
  end

  test "a reviewer is reminded to note what changed on a reship" do
    project = create_shipped_project
    project.reject!(reviewer: create_reviewer, reason: "Not yet.")
    project.reload.ship!(actor: project.user)
    sign_in_as create_reviewer

    get review_project_path(project, review_kind: "approve")

    assert_select "p", text: /say what changed since the last ship/i
  end
end
