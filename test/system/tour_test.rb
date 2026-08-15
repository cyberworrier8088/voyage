# frozen_string_literal: true

require "application_system_test_case"

# The walkthrough, in a browser: it has to actually find the things it points
# at, walk forwards and back, and be gone for good once it is closed.
class TourTest < ApplicationSystemTestCase
  def steps = Ui::TourComponent::HOME_STEPS
  def first_step = steps.first

  setup do
    @maker = create_veteran(name: "Cornifer", email: "cornifer@example.com",
                            slack_id: "U0MAPMAKER", tour_seen_at: nil)
    # The home walk somebody actually gets: it opens on the first quest already
    # ticked, so the account has to have a project on it. Without one the board
    # step holds instead, and there is no Next to press.
    create_project(user: @maker)
    sign_in_as(@maker)
  end

  test "it walks the home screen once, then never again" do
    visit overview_path

    # By the constant and not by the words: this is about the walk working,
    # and the copy is rewritten more often than the machinery.
    assert_selector ".tour__card", text: first_step[:title]
    assert_selector ".tour__card", text: "1 OF #{steps.size}"
    assert_no_selector ".tour__card", text: "Back"

    screenshot "40-tour"

    click_on "Next"

    assert_selector ".tour__card", text: steps[1][:title]

    click_on "Back"

    assert_selector ".tour__card", text: first_step[:title]

    click_on "Skip"

    assert_no_selector ".tour"
    # Written on the server, so it survives the next visit and the next
    # browser.
    assert_selector ".overview"
    visit overview_path

    assert_no_selector ".tour"
  end

  test "the last step ends it" do
    visit overview_path

    (steps.size - 1).times { click_on "Next" }

    assert_selector ".tour__card", text: "#{steps.size} OF #{steps.size}"

    click_on "Done"

    assert_no_selector ".tour"
    assert_not_nil @maker.reload.tour_seen_at
  end
end
