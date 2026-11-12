# frozen_string_literal: true

require "test_helper"

class ShareCardDeliveryTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user(username: "bramric",
                        experience_level: "experienced", guild: "Thorn")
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

  test "changing the card colour gets a new card rather than yesterday's" do
    get profile_card_path("bramric")
    before = @user.reload.share_card.blob.id

    @user.update!(card_color: "grape")
    get profile_card_path("bramric")

    assert_not_equal before, @user.reload.share_card.blob.id
  end

  test "the tag's address changes when the card does" do
    get profile_path("bramric")
    before = css_select("meta[property='og:image']").first["content"]

    @user.update!(card_color: "grape")
    get profile_path("bramric")

    assert_not_equal before, css_select("meta[property='og:image']").first["content"]
  end

  test "the page still renders when the card cannot be drawn" do
    was = ENV["MAGICK_BIN"]
    ENV["MAGICK_BIN"] = "voyage-no-such-binary"

    get profile_path("bramric")

    assert_response :success

    get profile_card_path("bramric")

    assert_redirected_to Keep::OG_IMAGE_URL
  ensure
    ENV["MAGICK_BIN"] = was
  end

  test "an admin viewing a suspended member's card gets a private, uncached response" do
    @user.suspend!(reason: "abuse")
    sign_in_as create_user(admin: true)

    get profile_card_path("bramric")

    assert_response :success
    assert_includes response.headers["Cache-Control"], "no-store"
    assert_not_includes response.headers["Cache-Control"], "public"
  end
end
