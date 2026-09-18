# frozen_string_literal: true

require "test_helper"

class MentionsTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @cornifer = create_user(username: "cornifer")
    @bramric = create_user(username: "bramric")
  end

  test "names are picked out of prose, not out of emails or doubled ats" do
    names = Mentions.names_in("Thanks @Cornifer and @bramric! Not me@x.com, not @@nope, not @a.")
    assert_equal %w[cornifer bramric], names
  end

  test "only real usernames become links, and the link is markdown" do
    linked = Mentions.link("hi @cornifer and @nobody", [ @cornifer ])
    assert_equal "hi [@cornifer](/u/cornifer) and @nobody", linked
    assert_includes MarkdownText.render(linked), %(href="/u/cornifer")
  end

  test "recording a mention notifies the person in the app and on Slack, but never the author" do
    project = create_shipped_project(user: @bramric)
    devlog = create_devlog(project, body: "Pairing with @cornifer on the ledger; @bramric wrote most of it, honestly.")

    assert devlog.mentions?(@cornifer)
    assert_not devlog.mentions?(@bramric)

    note = @cornifer.notifications.sole
    assert note.mention?
    assert_equal devlog, note.subject
    assert_equal "@bramric mentioned you", note.title
    assert_includes note.path, "#devlog_#{devlog.id}"
    assert_enqueued_with(job: SlackDmJob, args: [ { user_id: @cornifer.id, category: "mention",
                                                    text: "@bramric mentioned you in #{Keep::NAME}.",
                                                    path: note.path } ])
  end

  test "a muted category stays quiet on Slack but still shows in the app" do
    @cornifer.update!(muted_notices: [ "mention" ])
    project = create_shipped_project(user: @bramric)

    assert_no_enqueued_jobs(only: SlackDmJob) do
      ProfileComment.create!(user: @bramric, author: create_user, body: "Ask @cornifer, they know.")
    end
    assert_equal 1, @cornifer.notifications.mention.count
  end
end
