# frozen_string_literal: true

require "test_helper"

class DevlogCommentsTest < ActionDispatch::IntegrationTest
  setup do
    @owner = create_user(username: "bramric")
    @project = create_shipped_project(user: @owner)
    @devlog = create_devlog(@project)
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

  test "a devlog on a hidden profile is not accepting comments" do
    sign_in_as @visitor
    @owner.update!(profile_public: false)

    post devlog_comments_path(@devlog), params: { body: "Anyone home?" }
    assert_response :not_found
  end

  test "an empty comment bounces back with the reason" do
    sign_in_as @visitor

    post devlog_comments_path(@devlog), params: { body: "" }, headers: { "HTTP_REFERER" => feed_url }
    assert_redirected_to feed_url(anchor: dom_id(@devlog))
    assert_match(/Write something before you send it/, flash[:alert])
  end
end
