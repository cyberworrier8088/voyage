# frozen_string_literal: true

require "application_system_test_case"

# The one page a stranger can read, in a browser with no session at all.
#
# The share card is the reason this is a system test rather than another
# integration one: `og:image` is a promise that a URL returns a picture, and
# the only way to know it does is to let a real browser fetch it and say how
# big it came out.
class PublicProfileSystemTest < ApplicationSystemTestCase
  setup do
    @maker = create_user(username: "bramric", character_name: "Bramric",
                         character_class: "Wizard", guild: "Thorn",
                         name: "Real Name", email: "real@example.com")
  end

  test "a stranger reads the page and the card behind it actually loads" do
    visit profile_path("bramric")

    assert_selector "h1", text: "Bramric"
    assert_no_text "Real Name"

    screenshot "40-public-profile"

    # The card is no longer drawn on the page, so `og:image` is the only claim
    # left that a URL returns a picture. Fetch it the way a crawler would.
    card_url = find("meta[property='og:image']", visible: false)[:content]
    visit card_url

    # `naturalWidth` is zero for an image that has not loaded, so this is both
    # "it arrived" and "it is the size the tags say it is".
    assert_equal [ ShareCard::WIDTH, ShareCard::HEIGHT ], drawn_size(find("img"))
  end

  test "the share button knows which card to copy" do
    visit profile_path("bramric")

    panel = find("[data-controller='share']")
    button = panel.find("button", text: "Share")

    assert_equal "share#copyCard", button["data-action"]
    assert_equal profile_card_path("bramric"),
                 URI(panel["data-share-card-value"]).path
  end

  private

  # The card is drawn on the first request for it, so the fetch can outlast the
  # page load by however long ImageMagick takes.
  def drawn_size(image)
    deadline = Time.current + Capybara.default_max_wait_time
    size = [ 0, 0 ]

    while size == [ 0, 0 ] && Time.current < deadline
      size = evaluate_script("[arguments[0].naturalWidth, arguments[0].naturalHeight]", image)
      sleep 0.1 if size == [ 0, 0 ]
    end

    size
  end
end
