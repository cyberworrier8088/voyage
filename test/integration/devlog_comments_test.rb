# frozen_string_literal: true

require "test_helper"

class DevlogCommentsTest < ActionDispatch::IntegrationTest
  setup do
    @owner = create_user(username: "bramric")
    @project = create_shipped_project(user: @owner)
    @devlog = create_devlog(@project)
    Notification.where(user: @owner).delete_all
    @visitor = create_user(username: "cornifer")
  end

  test "a visitor can comment on a devlog and the owner hears about it" do
    sign_in_as @visitor

    post devlog_comments_path(@devlog), params: { body: "Love the ledger bit." },
                                         headers: { "HTTP_REFERER" => feed_url }
    comment = @devlog.devlog_comments.sole
    assert_redirected_to feed_url(anchor: dom_id(comment))

    note = @owner.notifications.sole
    assert note.comment?
    assert_equal comment, note.subject

    get project_path(@project)
    assert_select "##{dom_id(comment)}", text: /Love the ledger bit/
  end

  test "earlier commenters hear about a new comment once, and mentioned people only through the mention" do
    earlier = create_user(username: "quirrel")
    mentioned = create_user(username: "maplebrook")
    @devlog.devlog_comments.create!(author: earlier, body: "Nice.")
    @devlog.devlog_comments.create!(author: earlier, body: "Still nice.")
    @devlog.devlog_comments.create!(author: mentioned, body: "Agreed.")
    @devlog.devlog_comments.create!(author: @owner, body: "Thanks!")
    @devlog.devlog_comments.create!(author: @visitor, body: "First.")

    sign_in_as @visitor
    post devlog_comments_path(@devlog), params: { body: "@maplebrook did you try the loom?" }
    comment = @devlog.devlog_comments.newest_first.first

    reply = earlier.notifications.sole
    assert reply.comment?
    assert_equal comment, reply.subject
    assert_equal "#{@visitor.display_name} also commented on a devlog for #{@project.title}", reply.title
    assert_equal [ "mention" ], mentioned.notifications.pluck(:kind)
    assert_equal 1, @owner.notifications.count
    assert_empty @visitor.notifications

    sign_in_as earlier
    get notifications_path
    assert_select ".alerts__item", text: /also commented on a devlog/
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/devlog_thread_reply_notice.html"), response.body)
  end

  test "a mention in a comment links to the profile and notifies them" do
    sign_in_as @visitor
    friend = create_user(username: "maplebrook")

    post devlog_comments_path(@devlog), params: { body: "@maplebrook you should see this" }
    assert friend.notifications.mention.exists?

    get project_path(@project)
    assert_select "##{dom_id(@devlog)} a[href=?]", profile_path("maplebrook"), text: "@maplebrook"
  end

  test "the owner can remove somebody else's comment, and a stranger cannot" do
    comment = @devlog.devlog_comments.create!(author: @visitor, body: "Hm.")

    sign_in_as create_user(username: "stranger")
    delete devlog_comment_path(@devlog, comment)
    assert_response :not_found

    sign_in_as @owner
    delete devlog_comment_path(@devlog, comment)
    assert_redirected_to project_path(@project, anchor: dom_id(@devlog))
    assert_not DevlogComment.exists?(comment.id)
  end
end
