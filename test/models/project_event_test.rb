# frozen_string_literal: true

require "test_helper"

class ProjectEventTest < ActiveSupport::TestCase
  test "shipping writes the first entry in the trail" do
    project = create_project
    project.ship!(actor: project.user)

    event = project.events.sole
    assert event.shipped?
    assert event.shared?
    assert_equal project.user, event.actor
    assert project.submitted?
    assert project.shipped_at.present?
  end

  test "a second ship is a reship, and says so" do
    project = create_shipped_project
    project.reject!(reviewer: create_reviewer, reason: "Not yet.")
    project.ship!(actor: project.user)

    assert_equal %w[shipped rejected reshipped], project.events.oldest_first.pluck(:kind)
  end

  test "a submission already in the queue cannot be shipped again" do
    project = create_shipped_project

    assert_not project.ship!(actor: project.user)
    assert_equal 1, project.events.count
  end

  test "an approval writes the word to the participant and the case for it separately" do
    project = create_shipped_project
    reviewer = create_reviewer

    project.approve!(reviewer: reviewer, message: "Well made.", justification: "78 commits, pace checks out.")

    decision, justification = project.events.oldest_first.last(2)
    assert decision.approved?
    assert decision.shared?
    assert_equal "Well made.", decision.body

    assert justification.justified?
    assert justification.internal?
    assert_equal "78 commits, pace checks out.", justification.body

    assert project.reload.approved?
  end

  test "a rejection is public, and the project goes back to its owner" do
    project = create_shipped_project

    project.reject!(reviewer: create_reviewer, reason: "The demo 404s.")

    event = project.events.oldest_first.last
    assert event.rejected?
    assert event.shared?
    assert project.reload.rejected?
    assert project.shippable?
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

  test "the participant sees the shared entries and none of the internal ones" do
    project = create_shipped_project
    reviewer = create_reviewer
    project.comment!(actor: reviewer, body: "Suspicious commits.", internal: true)
    project.comment!(actor: reviewer, body: "Could you add a README?", internal: false)

    bodies = project.shared_events.map(&:body)
    assert_includes bodies, "Could you add a README?"
    assert_not_includes bodies, "Suspicious commits."
  end

  test "a comment cannot be empty" do
    project = create_shipped_project

    assert_raises(ActiveRecord::RecordInvalid) do
      project.comment!(actor: create_reviewer, body: "  ", internal: true)
    end
  end

  test "an entry cannot be rewritten once it is in the trail" do
    project = create_shipped_project
    event = project.events.sole

    assert_raises(ActiveRecord::ReadOnlyRecord) { event.update!(body: "something else") }
  end

  test "an edit by an admin lands in the trail with what moved" do
    project = create_shipped_project
    admin = create_user(admin: true)
    was = project.repo_url

    Current.actor = admin
    project.update!(repo_url: "https://github.com/hackclub/voyage")

    event = project.events.oldest_first.last
    assert event.edited?
    assert event.internal?
    assert_equal admin, event.actor
    assert_equal({ "from" => was, "to" => "https://github.com/hackclub/voyage" }, event.details["repo_url"])
  ensure
    Current.actor = nil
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
