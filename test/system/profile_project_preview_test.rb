# frozen_string_literal: true

require "application_system_test_case"

class ProfileProjectPreviewTest < ApplicationSystemTestCase
  test "the project preview stays one row so the comments keep their room on a desktop screen" do
    owner = create_veteran(name: "Xuan", username: "xuan")
    3.times { |n| create_project(user: owner, title: "Project #{n}", description: "A description long enough to wrap onto two lines of the card.") }
    sign_in_as(owner)
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))

    [ [ 1024, 700 ], [ 1280, 720 ], [ 1440, 900 ], [ 1920, 1080 ] ].each do |width, height|
      page.current_window.resize_to(width, height)
      visit profile_path("xuan")
      assert_selector "h3.ship-card__title", count: 2

      sizes = page.evaluate_script(<<~JS)
        (() => {
          const cards = [...document.querySelectorAll(".profile__section--cards .ship-card")]
          return {
            rows: new Set(cards.map((card) => Math.round(card.getBoundingClientRect().top))).size,
            comments: document.querySelector(".dock").getBoundingClientRect().top -
              document.querySelector("#comments").getBoundingClientRect().top
          }
        })()
      JS
      page.save_screenshot(Rails.root.join("tmp/screenshots/profile_preview_#{width}x#{height}.png").to_s)

      assert_equal 1, sizes["rows"], "project cards fit one row at #{width}x#{height}"
      assert_operator sizes["comments"], :>=, 100, "comments shown above the dock at #{width}x#{height}"
    end
  end
end
