# frozen_string_literal: true

require "test_helper"

# The words on somebody's page: the two they wrote themselves, and the ones
# other people left.
class ProfileNotesTest < ActionDispatch::IntegrationTest
  setup do
    @page = create_user(username: "bramric", character_name: "Bramric",
                        character_class: "Wizard", guild: "Thorn")
    @visitor = create_user(username: "cornifer", character_name: "Cornifer")
  end

  # --- What the owner writes -------------------------------------------------

  test "the tagline is the sentence under the name and the bio is the page" do
    @page.update!(tagline: "Building things that were not there before.",
                  bio: "Two winters in the archives.")

    get profile_path("bramric")

    assert_select "h1", /Bramric/
    assert_select "body", text: /Building things that were not there before\./
    assert_select "body", text: /Two winters in the archives\./
  end

  test "both are saved from the settings page" do
    sign_in_as(@page)

    patch profile_settings_path, params: {
      profile_public: "1", user: { tagline: "A short one.", bio: "A longer one." }
    }

    assert_equal "A short one.", @page.reload.tagline
    assert_equal "A longer one.", @page.bio
  end

  # Saving words must not be a way to hide the page by omission.
  test "saving words leaves the visibility switch where it was" do
    sign_in_as(@page)

    patch profile_settings_path, params: { profile_public: "1", user: { bio: "Words." } }

    assert @page.reload.profile_public?
  end

  test "a bio longer than the cap is refused" do
    sign_in_as(@page)

    patch profile_settings_path, params: { profile_public: "1", user: { bio: "x" * 2001 } }

    assert_nil @page.reload.bio
  end

  # --- What other people write -----------------------------------------------

  test "somebody signed in can leave a note and a stranger can read it" do
    sign_in_as(@visitor)
    post profile_comments_path(username: "bramric"), params: { body: "Good work." }

    reset!
    get profile_path("bramric")

    assert_select "#comments", text: /Good work\./
    assert_select "#comments", text: /Cornifer/
  end

  test "a stranger is offered no way to write one" do
    get profile_path("bramric")

    assert_select "#comments textarea", count: 0
    assert_select "#comments", text: /Nothing yet/
  end

  test "a hidden page takes no notes at all" do
    @page.update!(profile_public: false)
    sign_in_as(@visitor)

    assert_no_difference -> { ProfileComment.count } do
      post profile_comments_path(username: "bramric"), params: { body: "Hello?" }
    end

    assert_response :not_found
  end

  test "an empty note is refused rather than saved blank" do
    sign_in_as(@visitor)

    assert_no_difference -> { ProfileComment.count } do
      post profile_comments_path(username: "bramric"), params: { body: "  " }
    end
  end

  # --- Taking one back off ---------------------------------------------------

  test "the author, the owner and staff can each remove one" do
    [ @visitor, @page, create_user(role: :admin, username: "warden", character_name: "Warden") ]
      .each do |someone|
        comment = ProfileComment.create!(user: @page, author: @visitor, body: "Good work.")
        sign_in_as(someone)

        delete profile_comment_path(comment, username: "bramric")

        assert_not ProfileComment.exists?(comment.id), "#{someone.character_name} could not remove it"
        reset!
      end
  end

  test "anybody else gets the same 404 as a note that is not there" do
    comment = ProfileComment.create!(user: @page, author: @visitor, body: "Good work.")
    sign_in_as(create_user(username: "stranger", character_name: "Stranger"))

    delete profile_comment_path(comment, username: "bramric")

    assert_response :not_found
    assert ProfileComment.exists?(comment.id)
  end

  # A character with no calling recorded is a normal row, and half a pairing
  # with a separator hanging off it reads as something failing to load.
  test "the line above the name carries no separator when there is one word" do
    @page.update_columns(character_class: nil)

    get profile_path("bramric")

    assert_response :success
    assert_select "header p", text: /·/, count: 0
  end
end
