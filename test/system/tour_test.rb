# frozen_string_literal: true

require "application_system_test_case"

# The walkthrough, in a browser: it has to actually find the things it points
# at, walk forwards and back, and be gone for good once it is closed.
class TourTest < ApplicationSystemTestCase
  def steps = Ui::TourComponent::HOME_STEPS
  def first_step = steps.first

  setup do
    @maker = create_veteran(name: "Cornifer", email: "cornifer@example.com",
                            slack_id: "U0MAPMAKER", tour_seen_at: nil)
    # The home walk somebody actually gets: it opens on the first quest already
    # ticked, so the account has to have a project on it. Without one the board
    # step holds instead, and there is no Next to press.
    create_project(user: @maker)
    sign_in_as(@maker)
  end

  # The middle leg: it lands on the project it just made, explains the page,
  # and will not let go of the way home.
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

    # Held: the only thing on the screen that answers a click is the sidebar.
    assert_no_selector ".tour__card button", text: "Skip"
    assert_no_selector ".tour__card button", text: "Next"

    find(".sidebar__home").click

    assert_selector ".overview h1", text: "The Marchlands"
    assert_selector ".tour__card", text: first_step[:title]
  end

  test "it walks the home screen once, then never again" do
    visit overview_path

    # By the constant and not by the words: this is about the walk working,
    # and the copy is rewritten more often than the machinery.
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
    # Written on the server, so it survives the next visit and the next
    # browser.
    assert_selector ".overview"
    visit overview_path

    assert_no_selector ".tour"
  end

  # The second walk, on a submission's own page. Its own column, so finishing
  # the home walk does not silence it and finishing it does not re-pin the
  # starter quests.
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

  # The bug this fixes: the walk was only recorded by Done, so anybody who read
  # it and clicked away was shown the whole thing again on their next visit.
  test "the devlog walk is spent by being read, not by being finished" do
    @maker.update!(tour_seen_at: 1.day.ago, devlog_tour_seen_at: nil)
    project = @maker.projects.first

    visit project_path(project)

    assert_selector ".tour__card", text: Ui::TourComponent::DEVLOG_STEPS.first[:title]
    # The POST goes out beside the first paint rather than after it, so this
    # waits on it the way Capybara waits on anything else.
    assert_not_nil eventually { @maker.reload.devlog_tour_seen_at }

    visit project_path(project)

    assert_no_selector ".tour"
  end

  # Settings, for somebody who wants it again. It does not clear the column,
  # which would re-pin the starter quests on the way past.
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

    # The walk is what paid for the tutorial quest, so the card behind it ticks
    # without waiting for the next page load.
    assert_selector ".quests__task--done", text: "Complete the tutorial"
  end
end
