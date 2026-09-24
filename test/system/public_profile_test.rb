# frozen_string_literal: true

require "application_system_test_case"

class PublicProfileSystemTest < ApplicationSystemTestCase
  setup do
    @maker = create_user(username: "bramric",
                         experience_level: "experienced", guild: "Thorn",
                         name: "Real Name", email: "real@example.com")
  end

  test "a stranger reads the page and the card behind it actually loads" do
    visit profile_path("bramric")

    assert_selector "h1", text: "@bramric"
    assert_no_text "Real Name"

    screenshot "40-public-profile"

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
