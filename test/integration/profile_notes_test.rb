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
