# frozen_string_literal: true

require "application_system_test_case"

class TourSpriteTest < ApplicationSystemTestCase
  setup do
    @maker = create_veteran(name: "Cornifer", email: "cornifer@example.com",
                            slack_id: "U0MAPMAKER", tour_seen_at: nil)
    create_project(user: @maker)
    create_published_campaign
    sign_in_as(@maker)
  end

  test "Cecil faces the target from whichever side the card lands on" do
    visit overview_path

    assert_selector ".tour__card", text: Ui::TourComponent::HOME_STEPS.first[:title]
    assert_sprite "front"
    screenshot "tour-sprite-front"

    next_step
    next_step

    assert_selector ".tour__card", text: "That's one done"
    assert_sprite "cheer"
    screenshot "tour-sprite-cheer"

    next_step

    assert_selector ".tour__card", text: "What everyone's up to"
    pose, flipped, mirrored, target_right = evaluate_script(<<~JS)
      (() => {
        const tour = document.querySelector(".tour")
        const controller = window.Stimulus.getControllerForElementAndIdentifier(tour, "tour")
        const box = controller.steps[controller.index].node.getBoundingClientRect()
        const card = document.querySelector(".tour__card").getBoundingClientRect()
        return [controller.aim(box).pose, tour.classList.contains("tour--flipped"),
                tour.classList.contains("tour--mirrored"), box.left + box.width / 2 > card.left + card.width / 2]
      })()
    JS
    assert_sprite pose
    assert_equal target_right, flipped, "Cecil stands on the far end of the card from the target"
    assert_equal !target_right, mirrored, "Cecil points away from the target"
    screenshot "tour-sprite-pointing"
  end

  private

  def next_step
    find("#tour-title").click
    click_on "Next"
  end

  def assert_sprite(pose)
    assert_selector ".tour__sprite[src*='cecil-#{pose}-']"
  end
end
