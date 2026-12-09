# frozen_string_literal: true

require "test_helper"

class NoticesTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  def messages_from
    already = enqueued_jobs.size
    yield
    enqueued_jobs.drop(already)
                 .select { |job| job["job_class"] == "SlackDmJob" }
                 .map { |job| with_parts(ActiveJob::Arguments.deserialize(job["arguments"]).first) }
  end

  def with_parts(args)
    blocks = args[:blocks]
    button = blocks.select { |b| b["type"] == "actions" }.flat_map { |b| b["elements"] }.find { |e| e["url"] }
    args.merge(path: button["url"].delete_prefix(Rails.application.config.app_url))
  end

  test "a verdict carries the reviewer's words in full" do
    project = create_shipped_project
    reason = "The screenshot is of the editor rather than the thing running.\nSend the running thing."

    sent = messages_from do
      project.reject!(reviewer: create_reviewer, reason: reason)
    end.find { |m| m[:category] == "verdict" }

    assert_includes sent[:text], "was rejected"
    assert_includes sent[:text], "Send the running thing."
    entry = project.events.shared.where(kind: :rejected).last
    assert_equal "/projects/#{project.id}##{entry.anchor}", sent[:path]
  end

  test "every line of a quoted reason stays quoted" do
    project = create_shipped_project

    sent = messages_from do
      project.reject!(reviewer: create_reviewer, reason: "One.\nTwo.")
    end.find { |m| m[:category] == "verdict" }

    assert_includes sent[:text], ">One.\n>Two."
  end

  test "standing changes ride along with the verdict rather than arriving separately" do
    project = create_shipped_project

    sent = messages_from do
      project.approve!(reviewer: create_reviewer, message: "Good.", justification: "It works.")
    end

    assert_equal [ "verdict" ], sent.map { |m| m[:category] }
    assert_match(/New badge/, sent.sole[:text])
  end

  test "a circuit invitation's header names the inviter" do
    ada = connected_user(name: "Ada")
    circuit = create_circuit(ada)

    sent = messages_from do
      CircuitInvitation.invite!(circuit: circuit, inviter: ada, invitee: connected_user(name: "Bex"))
    end.find { |m| m[:category] == "circuit" }
    header = sent[:blocks].find { |block| block["type"] == "header" }.dig("text", "text")

    assert_includes header, "Ada"
  end

  test "a badge earned by shipping goes to the bell, not Slack" do
    project = create_project

    sent = messages_from { project.ship!(actor: project.user) }

    assert_empty sent
    assert project.user.notifications.exists?(title: "You've earned a new level or badge")
  end

  test "approving a project sums up its devlogs and quotes only the rejected ones" do
    project = create_shipped_project
    reviewer = create_reviewer
    kept = Array.new(2) { create_devlog(project) }
    dropped = create_devlog(project)
    kept.each { |devlog| devlog.approve!(reviewer: reviewer, note: "Nice detail.") }

    rejected = messages_from { dropped.reject!(reviewer: reviewer, note: "This repeats the last devlog.") }
    sent = messages_from do
      project.approve!(reviewer: reviewer, message: "Good.", justification: "It works.")
    end.find { |m| m[:category] == "verdict" }
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/verdict-devlog-summary.txt"), sent[:text])

    assert_empty rejected
    assert_includes sent[:text], "2 of your 3 devlogs were approved"
    assert_includes sent[:text], "This repeats the last devlog."
    assert_not_includes sent[:text], "Nice detail."
  end

  test "a reship counts only the devlogs answered since it" do
    project = create_shipped_project
    reviewer = create_reviewer
    create_devlog(project).approve!(reviewer: reviewer)
    project.approve!(reviewer: reviewer, message: "Good.", justification: "It works.")
    travel 1.minute
    project.ship!(actor: project.user)
    record_ship_hours(project, seconds: 0)
    create_devlog(project).approve!(reviewer: reviewer)

    sent = messages_from do
      project.approve!(reviewer: reviewer, message: "Again.", justification: "Still works.")
    end.find { |m| m[:category] == "verdict" }

    assert_includes sent[:text], "1 of your 1 devlog was approved"
  end
end
