# frozen_string_literal: true

require "test_helper"

# The second half of the way in. Aldren hands over one quest, the board lights
# it, the walkthrough will not let go of it, and pressing it lands here. So the
# form somebody meets on their first project is a different form from the one
# they meet on their fourth, and this is where that difference is pinned down.
class FirstProjectTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user(name: "Cornifer", tour_seen_at: nil)
    sign_in_as(@user)
  end

  test "the first form asks whether they know what to build" do
    get new_project_path

    assert_response :success
    assert_select "a[href=?]", new_project_path(idea: "no"), text: /Not yet/
  end

  # "I do not know what to make" is the commonest place a first project dies,
  # and the answer to it is a suggestion and a guide, not an empty field.
  test "not yet suggests a personal website, links the guide, and types the title in" do
    get new_project_path(idea: "no")

    assert_select "a[href=?]", "https://tribute.athena.hackclub.com"
    assert_select "#project_title[value=?]", "Personal website"
  end

  test "knowing what to build leaves the title alone" do
    get new_project_path(idea: "yes")

    assert_select "a[href=?]", "https://tribute.athena.hackclub.com", count: 0
    assert_select "#project_title[value=?]", "Personal website", count: 0
  end

  # A picture of a project that does not exist yet is a wall. Hackatime is a
  # thing to install rather than a thing to answer, so it is said to be
  # optional in as many words.
  test "the first form drops the screenshot and calls Hackatime optional" do
    get new_project_path

    assert_select "#project_screenshot", count: 0
    assert_select ".proof-of-work", text: /Optional/
  end

  test "every later form has the screenshot back" do
    create_project(user: @user)

    get new_project_path

    assert_select "#project_screenshot"
    assert_select ".proof-of-work", text: /Optional/, count: 0
  end

  # Saving a first project is not shipping it. Somebody who has just been
  # walked here by a tour has no reason to know that yet, so the notice says it.
  test "saving the first one says to come back and ship it when it is finished" do
    post projects_path, params: { project: { title: "Personal website", description: "A page about me." } }

    assert_redirected_to project_path(@user.projects.sole)
    follow_redirect!

    assert_select ".flash, [role=status]", text: /ship it here when it is finished/i
  end

  test "saving a later one keeps the plain draft notice" do
    create_project(user: @user)

    post projects_path, params: { project: { title: "Lumafly Lantern", description: "A lamp.",
                                             screenshot: screenshot_upload } }

    follow_redirect!

    assert_select ".flash, [role=status]", text: /ready for review/i
  end

  # --- The walkthrough's second leg ---------------------------------------

  test "the first form is walked round, and every step points at something real" do
    get new_project_path

    tour = css_select("[data-controller='tour']").first

    assert tour, "the first project form had no walkthrough"
    steps = JSON.parse(tour["data-tour-steps-value"])

    assert_equal Ui::TourComponent::FORM_STEPS.size, steps.size
    steps.filter_map { |step| step["target"] }.each { |target| assert_select target }
  end

  test "the walkthrough explains what Hackatime is before asking anybody to link it" do
    steps = Ui::TourComponent::FORM_STEPS.map { |step| step[:body] }.join(" ")

    assert_match(/counts the time you spend building/, steps)
  end

  test "somebody who has been shown round already is not shown round again" do
    @user.update!(tour_seen_at: Time.current)

    get new_project_path

    assert_select "[data-controller='tour']", count: 0
  end

  test "a later project is never walked round" do
    create_project(user: @user)

    get new_project_path

    assert_select "[data-controller='tour']", count: 0
  end

  # The one step with no way past it. Aldren just handed this quest over by
  # name; a walkthrough that points at it and then lets somebody wander off has
  # handed them nothing.
  test "the last step of the home walkthrough holds on the first quest" do
    last = Ui::TourComponent::STEPS.last

    assert_equal ".charter__task--lit", last[:target]
    assert last[:hold], "the last step of the walkthrough was skippable"
    assert Ui::TourComponent::STEPS[0..-2].none? { |step| step[:hold] },
           "only the last step may hold"
  end
end
