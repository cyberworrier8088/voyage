# frozen_string_literal: true

require "test_helper"

class ProjectTest < ActiveSupport::TestCase
  test "a user with submissions cannot be destroyed" do
    user = create_user
    create_project(user: user, hackatime_names: %w[alpha])

    assert_no_difference [ "User.count", "Project.count", "HackatimeLink.count" ] do
      assert_not user.destroy
    end

    assert_includes user.errors[:base], "Cannot delete record because dependent projects exist"
  end

  test "an oversized screenshot is rejected" do
    project = Project.new(user: create_user, title: "T", description: "D")
    project.screenshot.attach(screenshot_upload)
    project.screenshot.blob.update!(byte_size: Project::SCREENSHOT_MAX_BYTES + 1)

    assert_not project.valid?
    assert_includes project.errors[:screenshot].to_sentence, "smaller than"
  end

  test "a locked round blocks creating a submission" do
    Setting.lock!

    project = Project.new(user: create_user, title: "T", description: "D")
    project.screenshot.attach(screenshot_upload)

    assert_not project.save
    assert_includes project.errors[:base].to_sentence, "closed"
  end

  test "a locked round blocks updating an existing submission" do
    project = create_project
    Setting.lock!

    assert_not project.update(title: "Sneaky late edit")
    assert_equal "A Thing", project.reload.title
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

  test "a deleted submission is invisible to every query that is not the admin's" do
    project = create_project
    owner = project.user
    project.delete_by!(actor: create_user(admin: true))

    assert_empty Project.where(id: project.id)
    assert_empty owner.projects.where(id: project.id)
    assert_raises(ActiveRecord::RecordNotFound) { Project.find(project.id) }

    assert_equal project, Project.including_deleted.find(project.id)
    assert_includes Project.deleted, project
  end

  test "each ship covers the stretch from the previous verdict to being handed in" do
    reviewer = create_user(admin: true)
    project = create_shipped_project
    project.user.update!(hackatime_start_on: Date.new(2026, 6, 1))
    project.reject!(reviewer: reviewer, reason: "Needs a demo.")
    rejected_at = project.events.where(kind: :rejected).sole.created_at
    project.update!(status: :draft)
    project.ship!(actor: project.user)

    first, second = project.reload.ship_history

    assert_equal Date.new(2026, 6, 1), first.window_start.to_date
    assert_equal first.shipped_at, first.window_end
    assert_equal rejected_at, second.window_start
    assert_equal second.shipped_at, second.window_end
  end

  test "a taken-down submission cannot be shipped, decided or edited by its owner" do
    project = create_shipped_project
    project.delete_by!(actor: create_user(admin: true))

    assert_not project.shippable?
    assert_not project.decidable?
    assert_not project.owner_editable?
  end

  test "taking one down works while submissions are locked" do
    project = create_project
    Setting.lock!

    assert project.delete_by!(actor: create_user(admin: true))
  end
end
