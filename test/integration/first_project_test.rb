# frozen_string_literal: true

require "test_helper"

# The second half of onboarding. Aldren hands over one quest, the board lights
# it, the walkthrough will not let go of it, and pressing it lands here. So the
# form somebody meets on their first project is a different form from the one
# they meet on their fourth, and this is where that difference is pinned down.
class FirstProjectTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user(name: "Cornifer", tour_seen_at: nil)
    sign_in_as(@user)
  end

  # Asked across the whole window, on its own, before the form behind it is
  # worth reading. The walkthrough waits for an answer.
  test "the first form asks whether they know what to build, and blocks on it" do
    get new_project_path

    assert_response :success
    assert_select ".gate[role=dialog]" do
      assert_select "a[href=?]", new_project_path(idea: "no"), text: /Not yet/
      assert_select "a[href=?]", new_project_path(idea: "yes")
    end
    assert_select "[data-controller='tour']", count: 0
  end

  # "I do not know" is answered with an actual suggestion, on the same overlay,
  # and it is not past until they say they have read it.
  test "saying no shows the suggestion and holds until it is acknowledged" do
    get new_project_path(idea: "no")

    assert_select ".gate[role=dialog]" do
      assert_select "a[href=?]", "https://tribute.athena.hackclub.com"
      assert_select "a[href=?]", new_project_path(idea: "no", ack: "1")
    end
    assert_select "[data-controller='tour']", count: 0

    get new_project_path(idea: "no", ack: "1")

    assert_select ".gate", count: 0
    assert_select "[data-controller='tour']"
    assert_select "#project_title[value=?]", "Personal website"
  end

  # Two boxes out of the whole form are not optional, and saying so on the
  # label costs nothing.
  test "the title and the description are marked required" do
    get new_project_path(idea: "yes")

    assert_select "label[for=project_title] span", text: "*"
    assert_select "#project_title[required]"
    assert_select "#project_description[required]"
    assert_select "label[for=project_repo_url] span", count: 0
  end

  test "answering it puts the gate away and starts the walkthrough" do
    get new_project_path(idea: "yes")

    assert_select ".gate", count: 0
    assert_select "[data-controller='tour']"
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
    assert_select ".time-tracked", text: /Optional/
  end

  test "every later form has the screenshot back" do
    create_project(user: @user)

    get new_project_path

    assert_select "#project_screenshot"
    assert_select ".time-tracked", text: /Optional/, count: 0
  end

  # Saving a first project is not shipping it. Somebody who has just been
  # walked here by a tour has no reason to know that yet, so the notice says it.
  # Onto the project's own page, where the middle leg of the walkthrough is
  # waiting to point at it and then send them to the map.
  test "saving the first one lands on the project and says to ship it when it is finished" do
    post projects_path, params: { project: { title: "Personal website", description: "A page about me." } }

    assert_redirected_to Project.last
    follow_redirect!

    assert_select ".flash, [role=status]", text: /ship it here when it's finished/i
    assert_select ".tour"
  end

  # And that leg is only for the project they have just made. Anybody else
  # opening a project page gets no overlay over it.
  test "the middle leg is gone once there is more than one project" do
    create_project(user: @user)
    project = create_project(user: @user, title: "Second")

    get project_path(project)

    assert_select ".tour", false
  end

  test "saving a later one keeps the plain draft notice" do
    create_project(user: @user)

    post projects_path, params: { project: { title: "Lumafly Lantern", description: "A lamp.",
                                             screenshot: screenshot_upload } }

    follow_redirect!

    assert_select ".flash, [role=status]", text: /ship it when it's ready/i
  end

  # --- The walkthrough's second leg ---------------------------------------

  # Every step but the pair that swap: `.hackatime-connect` is on the page
  # until Hackatime is connected and `.hackatime-list` only after, and the
  # controller drops whichever of the two is not there. See
  # `tour_controller.js#rebuild`.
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

  test "the walkthrough explains what Hackatime is before asking anybody to link it" do
    steps = Ui::TourComponent::FORM_STEPS.map { |step| step[:body] }.join(" ")

    assert_match(/tracks how long you spend coding/, steps)
  end

  test "somebody who has been shown round already is not shown round again" do
    @user.update!(tour_seen_at: Time.current)

    get new_project_path(idea: "yes")

    assert_select "[data-controller='tour']", count: 0
  end

  test "a later project is never walked round" do
    create_project(user: @user)

    get new_project_path(idea: "yes")

    assert_select "[data-controller='tour']", count: 0
  end

  # The two steps with no way past them: connecting Hackatime, and saving the
  # thing. Everything the walkthrough insists on happens on this page.
  test "the form walkthrough holds on connecting Hackatime and on saving" do
    held = Ui::TourComponent::FORM_STEPS.select { |step| step[:hold] }

    assert_equal [ ".hackatime-connect", ".project-submit" ], held.map { |step| step[:target] }
  end

  # A field somebody has not filled in is the one thing that stops the
  # walkthrough moving on, and the card says which.
  test "the first step will not let go until the work has a title and a sentence" do
    step = Ui::TourComponent::FORM_STEPS.first

    assert_equal [ "#project_title", "#project_description" ], step[:require]
    assert step[:hint].present?
  end

  # The step that asks for the handshake, and the step that only exists once
  # it has happened. The walk is rebuilt when the picker arrives, so the second
  # takes the first one's place while nobody is looking. See
  # `tour_controller.js#rebuild`.
  test "the walkthrough asks for Hackatime and then asks what to link" do
    targets = Ui::TourComponent::FORM_STEPS.map { |step| step[:target] }

    assert_equal targets.index(".hackatime-connect") + 1, targets.index(".hackatime-list")

    pick = Ui::TourComponent::FORM_STEPS.find { |step| step[:target] == ".hackatime-list" }

    assert pick[:open], "the list has to be scrollable while the walk is pointing at it"
    assert_not pick[:hold], "picking a project is optional"
  end

  # --- The handshake in another tab ---------------------------------------

  # The form is half written when the walk asks for this, so the handshake goes
  # to a tab of its own and this page stays where it is. `hackatime-watch` is
  # what finds out it worked.
  test "the connect form opens in another tab and the page waits for it" do
    get new_project_path(idea: "yes")

    assert_select "form##{HackatimePickerComponent::CONNECT_FORM_ID}[target=_blank]"
    assert_select "[data-controller='hackatime-watch']"
    assert_select "turbo-frame#hackatime_picker"
  end

  test "the status endpoint answers with one boolean" do
    get hackatime_status_path

    assert_response :success
    assert_equal({ "connected" => false }, JSON.parse(response.body))

    @user.update!(hackatime_access_token: "tok", hackatime_user_id: "1")

    get hackatime_status_path

    assert_equal({ "connected" => true }, JSON.parse(response.body))
  end

  # What the watcher swaps in. A frame, so it lands where the connect button
  # was without the page around it moving.
  test "the picker endpoint answers with the frame" do
    get hackatime_picker_path

    assert_response :success
    assert_select "turbo-frame#hackatime_picker"
  end
end
