# frozen_string_literal: true

require "test_helper"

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

    post tour_path

    assert_equal 1, LedgerEntry.where(user: @user, kind: :onboarding_completed).count
  end

  test "the home walk opens the journal before explaining it" do
    get overview_path(tour: 1)

    steps = JSON.parse(css_select("[data-controller='tour']").first["data-tour-steps-value"])
    titles = steps.pluck("title")

    assert_equal [ "Open your journal", "Your journal" ], titles.values_at(2, 3)
    assert_select steps[3]["target"], count: 1
  end

  test "the devlog walk names the tracked hours the interval setting asks for" do
    Setting.current.update!(devlog_interval_seconds: 5 * 3600)
    @user.update!(tour_seen_at: Time.current)
    project = create_project(user: @user)

    get project_path(project, tour: "devlog")

    steps = JSON.parse(css_select("[data-controller='tour']").first["data-tour-steps-value"])
    assert(steps.any? { it["body"].include?("5 hours more of tracked coding time") }, steps.pluck("body").inspect)
  end

  test "the settings panel can ask for the home walk again" do
    @user.update!(tour_seen_at: Time.current)

    get overview_path

    assert_select "[data-controller='tour']", count: 0
    assert_select ".menu-panel a[href=?]", overview_path(tour: 1)

    get overview_path(tour: 1)

    tour = css_select("[data-controller='tour']").first

    assert tour, "asking for it again should draw it"
    steps = JSON.parse(tour["data-tour-steps-value"])

    assert_equal Ui::TourComponent::HOME_STEPS.size, steps.size
  end

  test "finishing the walk plays the first island's unlock on the next map visit, once" do
    campaign = create_published_campaign(region_id: WorldMap.region_id("quicksand-island"))

    post tour_path
    get overview_path

    assert_select "[data-region-unlock-target='overlay'][data-region=?]", campaign.region_id, count: 1

    get overview_path

    assert_select "[data-region-unlock-target='overlay'][data-region=?]", campaign.region_id, count: 0
  end

  test "the first quest in the journal leads to the projects page" do
    get overview_path

    assert_select "a[href=?]", projects_path, text: /Make your first project/
  end

  test "the practice form's Hackatime step lets the Connect button be clicked" do
    get new_project_path

    steps = JSON.parse(css_select("[data-controller='tour']").first["data-tour-steps-value"])
    step = steps.find { it["title"] == "Link Hackatime" }

    assert step["open"]
    assert_select step["target"], text: /Connect Hackatime/
  end

  test "a real project's page never carries the walk" do
    project = create_project(user: @user)

    get project_path(project)

    assert_response :success
    assert_select "[data-controller='tour']", count: 0
  end

  test "the projects page walk asks for a practice project" do
    get projects_path

    steps = JSON.parse(css_select("[data-controller='tour']").first["data-tour-steps-value"])

    assert_equal Ui::TourComponent::PROJECTS_STEPS.size, steps.size
    assert_equal "Start a practice project", steps.last["title"]
    assert_select "a[href=?]", new_project_path
  end

  test "the projects page walk has no Skip, since skipping it would lose the practice project" do
    get projects_path

    assert_select "[data-controller='tour']"
    assert_select "[data-tour-target='skip']", count: 0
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

  test "every step points at something that is on the page" do
    create_project(user: @user)
    create_published_campaign

    get overview_path

    steps = JSON.parse(css_select("[data-controller='tour']").first["data-tour-steps-value"])

    assert_equal Ui::TourComponent.home_steps(@user).size, steps.size
    assert steps.none? { it["target"] == ".quests__task--first" }, "a checked-off quest can't be held on"
    steps.filter_map { |step| step["target"] }.each { |target| assert_select target }
  end
end
