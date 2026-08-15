# frozen_string_literal: true

require "test_helper"

# The walkthrough on /home: who gets it, and how it stops coming back.
class TourTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_veteran(name: "Cornifer", tour_seen_at: nil)
    sign_in_as(@user)
  end

  test "somebody who has never been shown round gets it, once" do
    get overview_path

    assert_response :success
    assert_select "[data-controller='tour']"

    post tour_path

    assert_response :no_content
    assert_not_nil @user.reload.tour_seen_at

    get overview_path

    assert_select "[data-controller='tour']", count: 0
  end

  # The one arrival that matters: the last click of the way in lands on /home
  # with the walkthrough over it, rather than in the draft they just made.
  test "finishing the way in lands on the walkthrough" do
    newcomer = create_newcomer(name: "Quirrel", email: "quirrel@example.com",
                               onboarding_step: :first_project)
    sign_in_as(newcomer)

    post quest_onboarding_path(step: "first_project"),
         params: { project: { title: "A Thing", description: "It does things." } }
    post finish_onboarding_path(step: "first_project")

    assert_redirected_to overview_path
    follow_redirect!

    assert_select "[data-controller='tour']"
  end

  test "every step points at something that is on the page" do
    get overview_path

    steps = JSON.parse(css_select("[data-controller='tour']").first["data-tour-steps-value"])

    assert_equal Ui::TourComponent::STEPS.size, steps.size
    # A nil target is the welcome card, which points at nothing on purpose.
    steps.filter_map { |step| step["target"] }.each { |target| assert_select target }
  end

  # The rail and the corners are in the layout, so a step pointing at one of
  # them is only true while the rail has its links. It does not on the way in.
  test "the walkthrough stays off the onboarding flow" do
    newcomer = create_newcomer(name: "Quirrel", email: "quirrel@example.com")
    sign_in_as(newcomer)

    get onboarding_path(newcomer.onboarding_step)

    assert_select "[data-controller='tour']", count: 0
  end

  test "marking it seen twice does not move the date" do
    post tour_path
    seen = @user.reload.tour_seen_at

    post tour_path

    assert_equal seen, @user.reload.tour_seen_at
  end
end
