# frozen_string_literal: true

require "test_helper"

# The walkthrough on /home: who gets it, and how it stops coming back.
class TourTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_veteran(name: "Cornifer", tour_seen_at: nil)
    sign_in_as(@user)
  end

  # The walk is the last part of onboarding, so finishing it is what pays the
  # onboarding entry. Skipping counts: what is being paid for is having been
  # shown round once, not sitting through every card.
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

  # What the walk asks for instead of reloading the page under itself, so the
  # frame it answers into has to be in the reply as well as the board.
  test "the board answers on its own, in the frame the home screen holds it in" do
    post tour_path
    get quest_board_path

    assert_response :success
    assert_select "turbo-frame##{QuestBoardComponent::FRAME_ID} .quests__task--done .quests__name",
                  text: "Complete the tutorial"
    assert_select "body", count: 0
  end

  # Settings offers the walk again. Only this leg replays, and it does not
  # clear the column: putting "make your first project" back on the board of
  # somebody with four projects would be a lie.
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

  # The one arrival that matters: the last click of onboarding lands on the
  # form for the quest he just offered, with the walkthrough over it.
  test "finishing onboarding lands on the first project, being walked through" do
    newcomer = create_newcomer(name: "Quirrel", email: "quirrel@example.com",
                               onboarding_step: :first_project)
    sign_in_as(newcomer)

    post accept_onboarding_path(step: "first_project")
    post finish_onboarding_path(step: "first_project")

    assert_redirected_to new_project_path
    follow_redirect!

    # The question first, on its own, and the walkthrough behind it.
    assert_select ".gate"
    assert_select "[data-controller='tour']", count: 0
  end

  test "every step points at something that is on the page" do
    create_project(user: @user)

    get overview_path

    steps = JSON.parse(css_select("[data-controller='tour']").first["data-tour-steps-value"])

    assert_equal Ui::TourComponent::HOME_STEPS.size, steps.size
    # A nil target is the welcome card, which points at nothing on purpose.
    steps.filter_map { |step| step["target"] }.each { |target| assert_select target }
  end

  # Somebody who reached the map without building anything still gets pointed
  # at the quest, and cannot walk past it.
  test "the walk holds on the quest for somebody who has not done it" do
    get overview_path

    steps = JSON.parse(css_select("[data-controller='tour']").first["data-tour-steps-value"])
    held = steps.select { |step| step["hold"] }

    assert_equal [ ".quests__task--lit" ], held.map { |step| step["target"] }
    steps.filter_map { |step| step["target"] }.each { |target| assert_select target }
  end

  # And somebody who has just made one is shown it ticked instead, with
  # nothing in the way.
  test "the walk opens on the finished quest for somebody who has done it" do
    create_project(user: @user)

    get overview_path

    steps = JSON.parse(css_select("[data-controller='tour']").first["data-tour-steps-value"])

    assert_equal ".quests__task--first", steps[1]["target"]
    assert steps.none? { |step| step["hold"] }, "the walk round the map held somebody up"
    assert_equal ".next-step", steps.last["target"]
  end

  # The sidebar and the corners are in the layout, so a step pointing at one of
  # them is only true while the sidebar has its links. It does not on onboarding.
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
