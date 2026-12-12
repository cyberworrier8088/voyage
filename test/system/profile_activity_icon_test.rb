# frozen_string_literal: true

require "application_system_test_case"

class ProfileActivityIconTest < ApplicationSystemTestCase
  test "each activity icon is centred on the first line of its text, also when the text wraps" do
    welsey = create_user(username: "welsey")
    other = create_user(username: "cow")
    devlog = create_devlog(create_project(user: other, title: "Search + track lidar"))
    Like.create!(liker: welsey, likeable: devlog)
    create_devlog(create_project(user: welsey, title: "Pocket Voyagers"))
    sign_in_as(welsey)

    visit profile_path("welsey")
    assert_selector ".activity-item", text: "Liked a devlog on Search + track lidar"

    rows = page.evaluate_script(<<~JS)
      [...document.querySelectorAll(".activity-item")].map((row) => {
        const icon = row.querySelector(".activity-item__icon").getBoundingClientRect()
        const link = row.querySelector(".activity-item__text")
        const text = link.getBoundingClientRect()
        const line = parseFloat(getComputedStyle(link).lineHeight)
        return { offset: Math.abs((icon.top + icon.height / 2) - (text.top + line / 2)), lines: Math.round(text.height / line) }
      })
    JS
    assert rows.any? { |row| row["lines"] > 1 }, "one activity line wraps"
    rows.each { |row| assert_operator row["offset"], :<=, 1.5 }
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    find("[data-testid=profile-activity]").native.save_screenshot(Rails.root.join("tmp/screenshots/profile_activity_icons.png").to_s)
  end
end
