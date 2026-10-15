# frozen_string_literal: true

require "application_system_test_case"

class FeedTest < ApplicationSystemTestCase
  setup do
    @viewer = create_user(name: "Madeline", email: "madeline@example.com", username: "madeline")
    maker = create_user(name: "Theo", email: "theo@example.com", username: "theo")

    logged = create_project(user: maker, title: "Summit Tracker",
                            description: "Logs every climb and charts the strawberries collected.",
                            hackatime_names: %w[summit])
    @logged = create_devlog(logged, body: "Rewrote the renderer, it is about three times faster now.")
    quiet = create_project(user: maker, title: "Crystal Heart", description: "A tiny synth.", demo_url: "")
    @quiet = create_devlog(quiet, body: "Soldered the second board and checked every joint with the meter.")
  end

  test "feed cards show the byline, follow control, project links and devlog" do
    sign_in_as(@viewer)
    visit feed_path

    within "##{dom_id(@logged, :feed)}" do
      assert_selector ".feed-card__line", text: /on Summit Tracker/
      assert_selector ".feed-card__follow", text: "Follow"
      assert_text "three times faster"
      assert_link "Repository", href: "https://github.com/maker/a-thing"
      assert_link "Demo", href: "https://a-thing.example"
      assert_no_text "Logs every climb"
    end

    within "##{dom_id(@quiet, :feed)}" do
      assert_link "Repository"
      assert_no_link "Demo"
      assert_text "Soldered the second board and checked every joint with the meter."
    end

    screenshot "feed-desktop"

    page.current_window.resize_to(MobileViewport::WIDTH, MobileViewport::HEIGHT)
    screenshot "feed-mobile"
  end
end
