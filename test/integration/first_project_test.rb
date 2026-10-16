# frozen_string_literal: true

require "test_helper"

class FirstProjectTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user(name: "Cornifer", tour_seen_at: nil)
    create_tutorial_project(@user)
    sign_in_as(@user)
  end

  test "the first form asks whether they know what to build, and blocks on it" do
    get new_project_path

    assert_response :success
    assert_select "dialog.gate" do
      assert_select "a[href=?]", new_project_path(idea: "no"), text: /Not yet/
      assert_select "a[href=?]", new_project_path(idea: "yes")
    end
    assert_select "[data-controller='tour']", count: 0
  end

  test "saying no shows the suggestion and holds until it is acknowledged" do
    get new_project_path(idea: "no")

    assert_select "dialog.gate" do
      assert_select "a[href=?]", "https://tribute.athena.hackclub.com"
      assert_select "a[href=?]", new_project_path(idea: "no", ack: "1")
    end
    assert_select "[data-controller='tour']", count: 0

    get new_project_path(idea: "no", ack: "1")

    assert_select ".gate", count: 0
    assert_select "[data-controller='tour']"
    assert_select "#project_title[value=?]", "Personal website"
  end

  test "knowing what to build leaves the title alone" do
    get new_project_path(idea: "yes")

    assert_select "a[href=?]", "https://tribute.athena.hackclub.com", count: 0
    assert_select "#project_title[value=?]", "Personal website", count: 0
  end

  test "the first form drops the screenshot and calls Hackatime optional" do
    get new_project_path

    assert_select "#project_screenshot", count: 0
    assert_select ".time-tracked .plate__subtitle", text: /Optional/
  end

  test "every later form has the screenshot back" do
    create_project(user: @user)

    get new_project_path

    assert_select "#project_screenshot[data-controller~=dropzone][accept]"
    assert_select ".time-tracked .plate__subtitle", text: /Optional/, count: 0
  end

  test "saving the first one lands on the project and says to ship it when it is finished" do
    post projects_path, params: { project: { title: "Personal website", description: "A page about me." } }

    assert_redirected_to Project.last
    follow_redirect!

    assert_select ".flash, [role=status]", text: /ship your project here when it's finished/i
    assert_select ".tour"
  end

  test "the tutorial project does not count as the first one" do
    get projects_path

    assert_select ".collection a[href=?]", project_path(@user.tutorial_project), count: 0
    assert_select ".project-card", count: 0
  end

  test "the middle leg is gone once there is more than one project" do
    create_project(user: @user)
    project = create_project(user: @user, title: "Second")

    get project_path(project)

    assert_select ".tour", false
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

  test "the connect form opens in another tab and the page waits for it" do
    get new_project_path(idea: "yes")

    assert_select "form##{HackatimePickerComponent::CONNECT_FORM_ID}[target=_blank]"
    assert_select "[data-controller='connect-watch']", count: 2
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

  test "the picker endpoint answers with the frame" do
    get hackatime_picker_path

    assert_response :success
    assert_select "turbo-frame#hackatime_picker"
  end
end
