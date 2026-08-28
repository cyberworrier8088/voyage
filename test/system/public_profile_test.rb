# frozen_string_literal: true

require "application_system_test_case"

# The one page a stranger can read with no session at all.
#
# System test (not integration) because the og:image share card can only be
# verified by having a real browser actually fetch it and report its size.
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

    # Fetch og:image the way a crawler would, since the card isn't drawn on the page itself.
    card_url = find("meta[property='og:image']", visible: false)[:content]
    visit card_url

    # naturalWidth is 0 until loaded, so this confirms both arrival and correct size.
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

  # Card is drawn on first request, so the fetch may take as long as ImageMagick does.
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
