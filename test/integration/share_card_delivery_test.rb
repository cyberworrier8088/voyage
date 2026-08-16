# frozen_string_literal: true

require "test_helper"

class ShareCardDeliveryTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user(username: "bramric", character_name: "Bramric",
                        character_class: "Wizard", guild: "Thorn")
  end

  test "a stranger with no session gets the picture" do
    get profile_card_path("bramric")

    assert_response :success
    assert_equal "image/png", response.media_type
    assert_equal "\x89PNG".b, response.body[0, 4]
  end

  test "it is drawn once and then served from storage" do
    get profile_card_path("bramric")
    first = @user.reload.share_card.blob.id

    get profile_card_path("bramric")

    assert_equal first, @user.reload.share_card.blob.id
  end

  test "earning a coin gets a new card rather than yesterday's" do
    get profile_card_path("bramric")
    before = @user.reload.share_card.blob.id

    LedgerEntry.grant!(user: @user, kind: :onboarding_completed)
    get profile_card_path("bramric")

    assert_not_equal before, @user.reload.share_card.blob.id
  end

  # The address never changes, so the ETag is what saves the transfer for a
  # chat client that draws the same card over and over.
  test "a client that already has this card is told so rather than sent it again" do
    get profile_card_path("bramric")
    etag = response.headers["ETag"]

    assert etag.present?

    get profile_card_path("bramric"), headers: { "If-None-Match" => etag }

    assert_response :not_modified
    assert_predicate response.body, :empty?
  end

  test "it may be cached by anything that wants to" do
    get profile_card_path("bramric")

    assert_match(/public/, response.headers["Cache-Control"])
  end

  test "the save button asks for the file rather than the picture" do
    get profile_card_path("bramric", download: 1)

    assert_match(/^attachment/, response.headers["Content-Disposition"])
    assert_match(/bramric/, response.headers["Content-Disposition"])
  end

  # Same rule as the page: an opted-out card that answered differently from a
  # missing one would turn this route into a way of asking whether somebody is
  # in the program.
  test "an opted-out card is indistinguishable from a name nobody has" do
    @user.update!(profile_public: false)
    get profile_card_path("bramric")
    opted_out = response.status

    get profile_card_path("nobody-at-all")

    assert_equal opted_out, response.status
    assert_response :not_found
  end

  test "an old name finds the card at the new address" do
    @user.rename!("corr")

    get profile_card_path("bramric")

    assert_redirected_to profile_card_path("corr")
    assert_equal 301, response.status
  end

  test "the page points its tags at the card" do
    get profile_path("bramric")

    assert_select "meta[property='og:image']" do |tags|
      assert_includes tags.first["content"], profile_card_path("bramric")
    end
    assert_select "meta[property='og:image:width'][content=?]", ShareCard::WIDTH.to_s
    assert_select "meta[property='og:image:height'][content=?]", ShareCard::HEIGHT.to_s
  end

  # A chat client caches by URL. Without the digest in it, somebody who ranked
  # up would keep showing the card they had before.
  test "the tag's address changes when the card does" do
    get profile_path("bramric")
    before = css_select("meta[property='og:image']").first["content"]

    LedgerEntry.grant!(user: @user, kind: :onboarding_completed)
    get profile_path("bramric")

    assert_not_equal before, css_select("meta[property='og:image']").first["content"]
  end

  # Losing the picture is not worth losing the page over.
  test "the page still renders when the card cannot be drawn" do
    was = ENV["MAGICK_BIN"]
    ENV["MAGICK_BIN"] = "voyage-no-such-binary"

    get profile_path("bramric")

    assert_response :success

    get profile_card_path("bramric")

    assert_redirected_to Keep.hero_url
  ensure
    ENV["MAGICK_BIN"] = was
  end
end
