# frozen_string_literal: true

require "test_helper"

class ProjectEventTest < ActiveSupport::TestCase
  test "a submission already in the queue cannot be shipped again" do
    project = create_shipped_project

    assert_not project.ship!(actor: project.user)
    assert_equal 1, project.events.count
  end

  test "only one of two reviewers deciding at once gets to record a verdict" do
    project = create_shipped_project
    first = Project.find(project.id)
    second = Project.find(project.id)

    first.reject!(reviewer: create_reviewer, reason: "No.")

    assert_raises(ActiveRecord::RecordInvalid) do
      second.approve!(reviewer: create_reviewer, message: "Yes.", justification: "Because.")
    end
    assert project.reload.rejected?
  end

  test "a verdict lands even after the round has closed" do
    project = create_shipped_project
    Setting.current.update!(submissions_locked: true)

    project.approve!(reviewer: create_reviewer, message: "Fine.", justification: "Checked.")

    assert project.reload.approved?
  end

  test "an entry cannot be rewritten once it is in the trail" do
    project = create_shipped_project
    event = project.events.sole

    assert_raises(ActiveRecord::ReadOnlyRecord) { event.update!(body: "something else") }
  end

  test "a replaced screenshot is trailed even though it is not a column" do
    project = create_shipped_project
    Current.actor = create_user(admin: true)

    project.screenshot.attach(screenshot_upload)
    project.save!

    event = project.events.oldest_first.last
    assert event.edited?
    assert_equal "replaced", event.details.dig("screenshot", "to")
  ensure
    Current.actor = nil
  end

  test "an edit with nobody behind it is not attributed to anybody" do
    project = create_shipped_project

    project.update!(title: "Renamed in the console")

    assert_equal 1, project.events.count
  end

  test "status and shipped_at do not clutter the trail with edit entries" do
    project = create_project
    Current.actor = project.user

    project.ship!(actor: project.user)

    assert_equal %w[shipped], project.events.oldest_first.pluck(:kind)
  ensure
    Current.actor = nil
  end
end
