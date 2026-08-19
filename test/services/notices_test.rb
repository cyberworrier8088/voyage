# frozen_string_literal: true

require "test_helper"

class NoticesTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  # The text of every DM enqueued by the block, so a test can assert on what
  # somebody actually reads rather than on which method was called.
  def messages_from
    already = enqueued_jobs.size
    yield
    enqueued_jobs.drop(already)
                 .select { |job| job["job_class"] == "SlackDmJob" }
                 .map { |job| job["arguments"].first.symbolize_keys }
  end

  test "welcome points at the overview and says what to do first" do
    user = create_user
    sent = messages_from { Notices.welcome(user) }.sole

    assert_equal "welcome", sent[:category]
    assert_equal "/home", sent[:path]
    assert_includes sent[:text], user.display_name
  end

  test "a verdict carries the reviewer's words in full" do
    project = create_shipped_project
    reason = "The screenshot is of the editor rather than the thing running.\nSend the running thing."

    sent = messages_from do
      project.reject!(reviewer: create_reviewer, reason: reason)
    end.find { |m| m[:category] == "verdict" }

    assert_includes sent[:text], "was rejected"
    assert_includes sent[:text], "Send the running thing."
    # Straight to the entry in the history, which is where the words are.
    entry = project.events.shared.where(kind: :rejected).last
    assert_equal "/projects/#{project.id}##{entry.anchor}", sent[:path]
  end

  # Slack's blockquote is per line, so a paragraph break inside a quote would
  # drop the rest of the reviewer's message out of it.
  test "every line of a quoted reason stays quoted" do
    project = create_shipped_project

    sent = messages_from do
      project.reject!(reviewer: create_reviewer, reason: "One.\nTwo.")
    end.find { |m| m[:category] == "verdict" }

    assert_includes sent[:text], ">One.\n>Two."
  end

  # One decision, one DM. An approval that also crosses a rank and earns a
  # badge is still one message.
  test "standing changes ride along with the verdict rather than arriving separately" do
    project = create_shipped_project

    sent = messages_from do
      project.approve!(reviewer: create_reviewer, message: "Good.", justification: "It works.")
    end

    assert_equal [ "verdict" ], sent.map { |m| m[:category] }
    assert_match(/New badge/, sent.sole[:text])
  end

  test "shipping sends its own standing message because nothing else carries one" do
    project = create_project

    sent = messages_from { project.ship!(actor: project.user) }

    assert_equal [ "standing" ], sent.map { |m| m[:category] }
    assert_equal "/inventory", sent.sole[:path]
  end

  test "a grant says the amount and the reason it was given" do
    user = create_user

    sent = messages_from do
      LedgerEntry.grant!(user: user, kind: :granted, coins: 50, reason: "Ran the workshop.",
                   actor: create_user(admin: true))
    end.find { |m| m[:category] == "grant" }

    assert_includes sent[:text], "50 coins"
    assert_includes sent[:text], "Ran the workshop."
  end

  test "the two streak messages say what the run was and what is not lost" do
    user = create_user(streak_days: 4)

    at_risk = messages_from { Notices.streak_at_risk(user) }.sole
    ended = messages_from { Notices.streak_ended(user, was: 4) }.sole

    assert_includes at_risk[:text], "4 days"
    assert_includes ended[:text], "was taken back"
    assert_equal [ "streak", "streak" ], [ at_risk[:category], ended[:category] ]
  end

  test "a muted participant is sent nothing at all" do
    user = create_user
    user.keep_notices!([])

    assert_empty messages_from { Notices.welcome(user) }
  end
end
