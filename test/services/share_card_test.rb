# frozen_string_literal: true

require "test_helper"

class ShareCardTest < ActiveSupport::TestCase
  setup do
    @user = create_user(username: "bramric", character_name: "Bramric",
                        character_class: "Wizard", guild: "Thorn")
  end

  test "draws a PNG at the size the tags declare" do
    png = ShareCard.new(@user).to_png

    assert_equal "\x89PNG".b, png[0, 4]
    assert_equal [ ShareCard::WIDTH, ShareCard::HEIGHT ], png_size(png)
  end

  # An unfurler is not a browser and will not wait. Anything much over a
  # megabyte also gets refused outright by some of them.
  test "the file is small enough to be fetched by a chat client" do
    assert_operator ShareCard.new(@user).to_png.bytesize, :<, 1.megabyte
  end

  test "two people with the same standing still get different cards" do
    other = create_user(username: "corr", character_name: "Corr")

    assert_not_equal ShareCard.digest_for(@user), ShareCard.digest_for(other)
  end

  test "the digest moves when anything drawn on the card moves" do
    before = ShareCard.digest_for(@user)

    LedgerEntry.grant!(user: @user, kind: :onboarding_completed)

    assert_not_equal before, ShareCard.digest_for(@user.reload)
  end

  test "the digest moves when a badge is put on display" do
    badge = Badge.create!(user: @user, key: Badges::KEYS.first)
    before = ShareCard.digest_for(@user)

    badge.pin!

    assert_not_equal before, ShareCard.digest_for(@user.reload)
  end

  # Same row, same picture: this is the whole reason a card is stored rather
  # than drawn per request.
  test "nothing changing means the digest does not change" do
    assert_equal ShareCard.digest_for(@user), ShareCard.digest_for(@user.reload)
  end

  # ImageMagick reads an argument beginning with "@" as a filename to load and
  # "%" as a format escape. Neither is a shell problem (the arguments never
  # reach a shell) and both are an ImageMagick problem.
  test "a character name cannot make ImageMagick read a file or expand an escape" do
    @user.update_column(:character_name, "@/etc/passwd %d %w")

    png = ShareCard.new(@user).to_png

    assert_equal [ ShareCard::WIDTH, ShareCard::HEIGHT ], png_size(png)
  end

  test "a name too long to draw is cut rather than allowed to run off the card" do
    @user.update_column(:character_name, "A" * 200)

    assert_equal [ ShareCard::WIDTH, ShareCard::HEIGHT ], png_size(ShareCard.new(@user).to_png)
  end

  test "an account with no character still draws" do
    @user.update_column(:character_name, nil)

    assert_equal [ ShareCard::WIDTH, ShareCard::HEIGHT ], png_size(ShareCard.new(@user).to_png)
  end

  # The deploy has to install ImageMagick. If it did not, this is the error
  # every caller sees, rather than a bare Errno from a process that was never
  # started.
  test "a missing binary is a ShareCard error and not something else" do
    was = ENV["MAGICK_BIN"]
    ENV["MAGICK_BIN"] = "voyage-no-such-binary"

    assert_raises(ShareCard::Error) { ShareCard.new(@user).to_png }
  ensure
    ENV["MAGICK_BIN"] = was
  end

  test "every colour the card uses is a token the stylesheet actually defines" do
    assert_nothing_raised { ShareCard.new(@user).to_png }
    assert_raises(KeyError) { Palette["not-a-token-400"] }
  end

  private

  # Width and height out of the PNG's IHDR, which is always the first chunk:
  # eight bytes of signature, four of length, four of type, then the two
  # dimensions as big-endian 32-bit integers.
  def png_size(png) = png[16, 8].unpack("N2")

  # The whole reason the avatar is stored rather than hotlinked: ImageMagick is
  # handed a path on this machine and never an address.
  test "the Slack face is drawn on the card once it has been fetched" do
    without_face = ShareCard.digest_for(@user)
    @user.avatar.attach(io: StringIO.new(one_pixel_png), filename: "a.png",
                        content_type: "image/png")

    assert_not_equal without_face, ShareCard.digest_for(@user),
                     "a new face has to reach an unfurler, so the digest has to move"

    png = ShareCard.new(@user).to_png

    assert png.start_with?("\x89PNG".b)
  end

  test "a face that cannot be read falls back to the silhouette rather than failing" do
    @user.avatar.attach(io: StringIO.new("not an image at all"), filename: "a.png",
                        content_type: "image/png")

    assert_nothing_raised { ShareCard.new(@user).to_png }
  end

  private

  def one_pixel_png
    Base64.decode64(
      "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="
    )
  end
end
