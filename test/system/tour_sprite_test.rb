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
    side = evaluate_script(<<~JS)
      window.Stimulus.getControllerForElementAndIdentifier(document.querySelector(".tour"), "tour").side
    JS
    assert_sprite({ "left" => "right", "right" => "left", "top" => "down", "bottom" => "up" }.fetch(side))
    assert_equal side == "left", page.has_css?(".tour--flipped", wait: 0)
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
