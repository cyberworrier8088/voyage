# frozen_string_literal: true

require "application_system_test_case"

class TourTest < ApplicationSystemTestCase
  def steps = Ui::TourComponent::HOME_STEPS
  def first_step = steps.first

  setup do
    @maker = create_veteran(name: "Cornifer", email: "cornifer@example.com",
                            slack_id: "U0MAPMAKER", tour_seen_at: nil)
    # Home walk opens on the first quest already ticked, which requires a
    # project; without one the board step holds and there's no Next to press.
    create_project(user: @maker)
    sign_in_as(@maker)
  end

  test "the project page holds the walk until they go home" do
    maker = create_user(name: "Hornet", email: "hornet@example.com",
                        slack_id: "U0HORNET", tour_seen_at: nil)
    sign_in_as(maker)

    visit new_project_path(idea: "yes")
    fill_in "Title", with: "Personal website"
    fill_in "Description", with: "A page about me."
    click_on "Create"

    assert_selector ".tour__card", text: Ui::TourComponent::SHOW_STEPS.first[:title]

    click_on "Next"
    click_on "Next"

    # Only the sidebar responds to a click while the walk is held.
    assert_no_selector ".tour__card button", text: "Skip"
    assert_no_selector ".tour__card button", text: "Next"

    find(".sidebar__home").click

    assert_selector ".overview h1", text: "The Marchlands"
    assert_selector ".tour__card", text: first_step[:title]
  end

  test "it walks the home screen once, then never again" do
    visit overview_path

    # Asserts against the constant, not hardcoded copy: copy changes more
    # often than the walk mechanics this test cares about.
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
    # Recorded server-side, so it survives the next visit/browser.
    assert_selector ".overview"
    visit overview_path

    assert_no_selector ".tour"
  end

  # Own column (devlog_tour_seen_at), independent of the home walk's.
  test "the devlog walk plays once and no more" do
    @maker.update!(tour_seen_at: 1.day.ago, devlog_tour_seen_at: nil)
    project = @maker.projects.first

    visit project_path(project)

    assert_selector ".tour__card", text: Ui::TourComponent::DEVLOG_STEPS.first[:title]

    (Ui::TourComponent::DEVLOG_STEPS.size - 1).times { click_on "Next" }
    click_on "Done"

    assert_no_selector ".tour"
    assert_not_nil @maker.reload.devlog_tour_seen_at

    visit project_path(project)

    assert_no_selector ".tour"
  end

  # Regression guard: used to only record on Done, so clicking away mid-walk
  # replayed the whole thing next visit.
  test "the devlog walk is spent by being read, not by being finished" do
    @maker.update!(tour_seen_at: 1.day.ago, devlog_tour_seen_at: nil)
    project = @maker.projects.first

    visit project_path(project)

    assert_selector ".tour__card", text: Ui::TourComponent::DEVLOG_STEPS.first[:title]
    # POST fires alongside first paint, so `eventually` waits for it like
    # any other async assertion.
    assert_not_nil eventually { @maker.reload.devlog_tour_seen_at }

    visit project_path(project)

    assert_no_selector ".tour"
  end

  test "the devlog walk can be asked for again from settings" do
    @maker.update!(tour_seen_at: 1.day.ago, devlog_tour_seen_at: 1.day.ago)
    seen = @maker.devlog_tour_seen_at
    project = @maker.projects.first

    visit project_path(project, tour: "devlog")

    assert_selector ".tour__card", text: Ui::TourComponent::DEVLOG_STEPS.first[:title]
    assert_equal seen.to_i, @maker.reload.devlog_tour_seen_at.to_i
  end

  test "the last step ends it" do
    visit overview_path

    (steps.size - 1).times { click_on "Next" }

    assert_selector ".tour__card", text: "#{steps.size} OF #{steps.size}"

    click_on "Done"

    assert_no_selector ".tour"
    assert_not_nil @maker.reload.tour_seen_at

    # Completing the walk pays the tutorial quest immediately, no reload needed.
    assert_selector ".quests__task--done", text: "Complete the tutorial"
  end
end
