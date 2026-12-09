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

  test "the campaign step points at the Quicksand Island campaign" do
    create_published_campaign(region_id: WorldMap.region_id("quicksand-island"), title: "Sinking Sands")
    create_published_campaign(region_id: WorldMap.region_id("mount-blair"), title: "Up the Mountain")

    get overview_path(tour: 1)
    File.write(Rails.root.join("tmp/screenshots/tour_campaign_step.html"), response.body)

    steps = JSON.parse(css_select("[data-controller='tour']").first["data-tour-steps-value"])
    target = steps.find { it["title"] == "Start a campaign" }["target"]
    assert_select target, count: 1, text: /Sinking Sands/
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

    assert_equal Ui::TourComponent::HOME_STEPS.size, steps.size
    steps.filter_map { |step| step["target"] }.each { |target| assert_select target }
  end
end
