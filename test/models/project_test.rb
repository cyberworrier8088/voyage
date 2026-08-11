# frozen_string_literal: true

require "test_helper"

class ProjectTest < ActiveSupport::TestCase
  test "a user has many projects and a project has one user" do
    user = create_user
    a = create_project(user: user, title: "First")
    b = create_project(user: user, title: "Second")

    assert_equal [ b, a ], user.projects.newest_first.to_a
    assert_equal user, a.user
    assert_equal 2, user.projects.count
  end

  test "destroying a user destroys their projects and links" do
    user = create_user
    create_project(user: user, hackatime_names: %w[alpha])

    assert_difference [ "Project.count", "HackatimeLink.count" ], -1 do
      user.destroy!
    end
  end

  test "title and description are required" do
    project = Project.new(user: create_user)
    project.screenshot.attach(screenshot_upload)

    assert_not project.valid?
    assert_includes project.errors[:title], "can't be blank"
    assert_includes project.errors[:description], "can't be blank"
  end

  # --- Screenshot ------------------------------------------------------

  test "a screenshot is required" do
    project = Project.new(user: create_user, title: "T", description: "D")

    assert_not project.valid?
    assert_includes project.errors[:screenshot], "can't be blank"
  end

  test "a screenshot must be an image" do
    project = Project.new(user: create_user, title: "T", description: "D")
    project.screenshot.attach(screenshot_upload(filename: "not_an_image.txt", type: "text/plain"))

    assert_not project.valid?
    assert_includes project.errors[:screenshot].to_sentence, "must be an image"
  end

  test "a screenshot with an image content type is accepted" do
    project = Project.new(user: create_user, title: "T", description: "D")
    project.screenshot.attach(screenshot_upload)

    assert project.valid?, project.errors.full_messages.to_sentence
  end

  test "an oversized screenshot is rejected" do
    project = Project.new(user: create_user, title: "T", description: "D")
    project.screenshot.attach(screenshot_upload)
    project.screenshot.blob.update!(byte_size: Project::SCREENSHOT_MAX_BYTES + 1)

    assert_not project.valid?
    assert_includes project.errors[:screenshot].to_sentence, "smaller than"
  end

  # --- Submission lock -------------------------------------------------

  test "a locked round blocks creating a submission" do
    Setting.lock!

    project = Project.new(user: create_user, title: "T", description: "D")
    project.screenshot.attach(screenshot_upload)

    assert_not project.save
    assert_includes project.errors[:base].to_sentence, "sealed"
  end

  test "a locked round blocks updating an existing submission" do
    project = create_project
    Setting.lock!

    assert_not project.update(title: "Sneaky late edit")
    assert_equal "A Thing", project.reload.title
  end

  test "an admin can bypass the lock explicitly" do
    project = create_project
    Setting.lock!

    project.bypass_submission_lock = true

    assert project.update(title: "Corrected by a reviewer")
    assert_equal "Corrected by a reviewer", project.reload.title
  end

  test "unlocking restores writes" do
    project = create_project
    Setting.lock!
    Setting.unlock!

    assert project.update(title: "Fine now")
  end

  # --- Hackatime links -------------------------------------------------

  test "counted hours sum the linked projects" do
    project = create_project(hackatime_names: %w[alpha beta])
    project.hackatime_links.first.update!(counted_seconds: 3600)
    project.hackatime_links.last.update!(counted_seconds: 1800)

    assert_equal 5400, project.reload.counted_seconds
    assert_in_delta 1.5, project.counted_hours, 0.01
  end

  test "the same hackatime project cannot be linked twice" do
    project = create_project(hackatime_names: %w[alpha])
    duplicate = project.hackatime_links.build(hackatime_project_name: "alpha")

    assert_not duplicate.valid?
    assert_includes duplicate.errors[:hackatime_project_name].to_sentence, "already linked"
  end

  # --- URLs -------------------------------------------------------------

  test "accepts http and https urls" do
    project = create_project
    assert project.update(repo_url: "https://github.com/me/thing", demo_url: "http://demo.example")
  end

  test "rejects a url smuggling a second scheme past a newline" do
    project = create_project
    project.repo_url = "https://ok.example\njavascript:alert(1)"

    assert_not project.valid?
    assert_includes project.errors[:repo_url].to_sentence, "single http"
  end

  test "rejects non-http schemes" do
    project = create_project

    [ "javascript:alert(1)", "data:text/html,x", "ftp://example.com", "/relative" ].each do |url|
      project.repo_url = url
      assert_not project.valid?, "#{url} should be rejected"
    end
  end

  test "allows blank urls" do
    project = create_project
    assert project.update(repo_url: "", demo_url: nil)
  end
end
