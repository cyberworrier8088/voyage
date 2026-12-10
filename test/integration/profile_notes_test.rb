# frozen_string_literal: true

require "test_helper"

class ProfileNotesTest < ActionDispatch::IntegrationTest
  setup do
    @page = create_user(username: "bramric",
                        experience_level: "experienced", guild: "Thorn")
    @visitor = create_user(username: "cornifer")
  end

  test "somebody signed in can leave a note and a stranger can read it" do
    sign_in_as(@visitor)
    post profile_comments_path(username: "bramric"), params: { body: "Good work." }

    reset!
    get profile_path("bramric")

    assert_select "#comments", text: /Good work\./
    assert_select "#comments", text: /@cornifer/
  end

  test "markup in a note renders as text, and its links and tables keep working" do
    sign_in_as(@visitor)
    body = "<img src=x onerror=alert(1)> <script>alert(2)</script> [ok](https://example.com)\n\n" \
           "| a | b |\n|---|---|\n| 1 | 2 |"
    post profile_comments_path(username: "bramric"), params: { body: body }

    reset!
    get profile_path("bramric")

    assert_select "#comments .devlog-body script", count: 0
    assert_select "#comments .devlog-body img", count: 0
    assert_select "#comments .devlog-body [onerror]", count: 0
    assert_select "#comments .devlog-body a[href='https://example.com'][rel='nofollow noopener']", text: "ok"
    assert_select "#comments .devlog-body table td", text: "2"
    assert_select "#comments", text: /alert\(2\)/
  end

  test "the author, the owner and staff can each remove one" do
    [ @visitor, @page, create_user(role: :admin, username: "warden") ]
      .each do |someone|
        comment = ProfileComment.create!(user: @page, author: @visitor, body: "Good work.")
        sign_in_as(someone)

        delete profile_comment_path(comment, username: "bramric")

        assert_not ProfileComment.exists?(comment.id), "@#{someone.username} could not remove it"
        reset!
      end
  end

  test "anybody else gets the same 404 as a note that is not there" do
    comment = ProfileComment.create!(user: @page, author: @visitor, body: "Good work.")
    sign_in_as(create_user(username: "stranger"))

    delete profile_comment_path(comment, username: "bramric")

    assert_response :not_found
    assert ProfileComment.exists?(comment.id)
  end
end
