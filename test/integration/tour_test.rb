# frozen_string_literal: true

require "test_helper"

# The walkthrough on /home: who gets it, and how it stops coming back.
class TourTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_veteran(name: "Cornifer", tour_seen_at: nil)
    sign_in_as(@user)
  end

  test "finishing the walk pays the onboarding entry" do
    assert_equal 0, LedgerEntry.where(user: @user, kind: :onboarding_completed).count

    post tour_path

    entry = LedgerEntry.where(user: @user, kind: :onboarding_completed).sole

    assert_equal LedgerEntry::COIN_VALUES.fetch("onboarding_completed"), entry.coins

    # And never twice, however many times the page says it is done.
    post tour_path

    assert_equal 1, LedgerEntry.where(user: @user, kind: :onboarding_completed).count
  end

  test "the tutorial quest is on the board, and ticks when the walk ends" do
    get overview_path

    assert_select ".quests__name", text: "Complete the tutorial"
    assert_select ".quests__task--done .quests__name", text: "Complete the tutorial", count: 0

    post tour_path
    get overview_path

    assert_select ".quests__task--done .quests__name", text: "Complete the tutorial"
  end

  test "the board answers on its own, in the frame the home screen holds it in" do
    post tour_path
    get quest_board_path

    assert_response :success
    assert_select "turbo-frame##{QuestBoardComponent::FRAME_ID} .quests__task--done .quests__name",
                  text: "Complete the tutorial"
    assert_select "body", count: 0
  end

  # Doesn't clear tour_seen_at — replaying the walk shouldn't re-pin
  # "make your first project" for someone with existing projects.
  test "the settings panel can ask for the home walk again" do
    @user.update!(tour_seen_at: Time.current)

    get overview_path

    assert_select "[data-controller='tour']", count: 0
    assert_select ".menu-bar a[href=?]", overview_path(tour: 1)

    get overview_path(tour: 1)

    tour = css_select("[data-controller='tour']").first

    assert tour, "asking for it again should draw it"
    steps = JSON.parse(tour["data-tour-steps-value"])

    assert_equal Ui::TourComponent::HOME_STEPS.size, steps.size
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

  test "finishing onboarding lands on the first project, being walked through" do
    newcomer = create_newcomer(name: "Quirrel", email: "quirrel@example.com",
                               onboarding_step: :first_project)
    sign_in_as(newcomer)

    post accept_onboarding_path(step: "first_project")
    post finish_onboarding_path(step: "first_project")

    assert_redirected_to new_project_path
    follow_redirect!

    assert_select ".gate"
    assert_select "[data-controller='tour']", count: 0
  end

  test "every step points at something that is on the page" do
    create_project(user: @user)

    get overview_path

    steps = JSON.parse(css_select("[data-controller='tour']").first["data-tour-steps-value"])

    assert_equal Ui::TourComponent::HOME_STEPS.size, steps.size
    # nil target (welcome card) points at nothing on purpose — skip it.
    steps.filter_map { |step| step["target"] }.each { |target| assert_select target }
  end

  test "the walk holds on the quest for somebody who has not done it" do
    get overview_path

    steps = JSON.parse(css_select("[data-controller='tour']").first["data-tour-steps-value"])
    held = steps.select { |step| step["hold"] }

    assert_equal [ ".quests__task--lit" ], held.map { |step| step["target"] }
    steps.filter_map { |step| step["target"] }.each { |target| assert_select target }
  end

  test "the walk opens on the finished quest for somebody who has done it" do
    create_project(user: @user)

    get overview_path

    steps = JSON.parse(css_select("[data-controller='tour']").first["data-tour-steps-value"])

    assert_equal ".quests__task--first", steps[1]["target"]
    assert steps.none? { |step| step["hold"] }, "the walk round the map held somebody up"
    assert_equal ".next-step", steps.last["target"]
  end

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
