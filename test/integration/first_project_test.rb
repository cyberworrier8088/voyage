# frozen_string_literal: true

require "test_helper"

class FirstProjectTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user(name: "Cornifer", tour_seen_at: nil)
    create_tutorial_project(@user)
    sign_in_as(@user)
  end

  test "the tutorial project does not count as the first one" do
    get projects_path

    assert_select ".collection a[href=?]", project_path(@user.tutorial_project), count: 0
    assert_select ".project-card", count: 0
  end

  SWAPPED = [ ".hackatime-connect", ".hackatime-list" ].freeze

  test "the first form is walked round, and every step points at something real" do
    get new_project_path(idea: "yes")

    tour = css_select("[data-controller='tour']").first

    assert tour, "the first project form had no walkthrough"
    steps = JSON.parse(tour["data-tour-steps-value"])

    assert_equal Ui::TourComponent::FORM_STEPS.size, steps.size

    targets = steps.filter_map { |step| step["target"] }
    (targets - SWAPPED).each { |target| assert_select target }

    assert_select ".hackatime-connect"
    assert_select ".hackatime-list", count: 0
  end
end
