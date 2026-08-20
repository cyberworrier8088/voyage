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

  # This used to assert the opposite: that destroying a user took their
  # submissions with them. It is the one path that could erase a submission,
  # and every trail entry and ledger row hanging off it, without anybody having
  # decided to erase anything, so it is now refused. Nothing in the app deletes
  # a user; this is what keeps that true if something later tries.
  test "a user with submissions cannot be destroyed" do
    user = create_user
    create_project(user: user, hackatime_names: %w[alpha])

    assert_no_difference [ "User.count", "Project.count", "HackatimeLink.count" ] do
      assert_not user.destroy
    end

    assert_includes user.errors[:base], "Cannot delete record because dependent projects exist"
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
    assert_includes project.errors[:base].to_sentence, "closed"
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

  # --- Taken down, never gone ---------------------------------------------

  test "taking a submission down keeps the row and logs who did it" do
    admin = create_user(admin: true)
    project = create_project

    assert_difference "ProjectEvent.count", 1 do
      assert project.delete_by!(actor: admin, reason: "Not a real submission.")
    end

    assert project.deleted?
    assert_equal 1, Project.including_deleted.where(id: project.id).count

    entry = project.events.last
    assert_equal "deleted", entry.kind
    assert_equal admin, entry.actor
    assert_equal "Not a real submission.", entry.body
    # Internal: the reason is written for the next admin to read, and the
    # participant cannot open the submission at all any more.
    assert_equal "internal", entry.visibility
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

  # The window a ship covers is what the Telescreen link is filtered by, so a
  # reviewer opens it on the heartbeats behind the hours and nothing else.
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

  # The whole point of the rule. Somebody was told this counted.
  test "an approved submission cannot be taken down by anybody" do
    project = create_shipped_project
    project.approve!(reviewer: create_user(admin: true), message: "Good.", justification: nil)

    assert_not project.deletable?

    assert_no_difference "ProjectEvent.count" do
      assert_not project.delete_by!(actor: create_user(admin: true))
    end

    assert_not project.reload.deleted?
  end

  test "a taken-down submission can be put back, and that is logged too" do
    admin = create_user(admin: true)
    project = create_project
    project.delete_by!(actor: admin)

    assert_difference "ProjectEvent.count", 1 do
      assert project.restore_by!(actor: admin)
    end

    assert_not project.deleted?
    assert_equal "restored", project.events.last.kind
    assert_equal admin, project.events.last.actor
    assert_includes Project.all, project
  end

  # Both of these are refusals the participant would otherwise never see
  # explained: their submission is simply gone from their list, and a stale tab
  # must not be able to act on it.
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
