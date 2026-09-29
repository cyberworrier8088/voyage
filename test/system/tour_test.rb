# frozen_string_literal: true

require "application_system_test_case"

class TourTest < ApplicationSystemTestCase
  def steps = Ui::TourComponent::HOME_STEPS
  def first_step = steps.first

  setup do
    @maker = create_veteran(name: "Cornifer", email: "cornifer@example.com",
                            slack_id: "U0MAPMAKER", tour_seen_at: nil)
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
    page.execute_script(<<~JS)
      const tour = window.Stimulus.getControllerForElementAndIdentifier(document.querySelector(".tour"), "tour")
      tour.move(tour.steps.length - 1)
    JS
    assert_selector ".tour__card", text: Ui::TourComponent::FORM_STEPS.last[:title]
    click_on "Create project"

    assert_selector ".tour__card", text: Ui::TourComponent::SHOW_STEPS.first[:title]

    next_step
    next_step

    assert_no_selector ".tour__card button", text: "Skip"
    assert_no_selector ".tour__card button", text: "Next"

    find(".sidebar__logo").click

    assert_selector ".overview h1", text: "The Marchlands"
    assert_selector ".tour__card", text: first_step[:title]
  end

  test "it walks the home screen once, then never again" do
    visit overview_path

    assert_selector ".tour__card", text: first_step[:title]
    assert_selector ".tour__card", text: "1 OF #{steps.size}"
    assert_no_selector ".tour__card", text: "Back"

    screenshot "40-tour"

    next_step

    assert_selector ".tour__card", text: steps[1][:title]

    click_on "Back"

    assert_selector ".tour__card", text: first_step[:title]

    click_on "Skip"

    assert_no_selector ".tour"
    assert_selector ".overview"
    visit overview_path

    assert_no_selector ".tour"
  end

  test "the devlog walk is spent by being read, not by being finished" do
    @maker.update!(tour_seen_at: 1.day.ago, devlog_tour_seen_at: nil)
    project = @maker.projects.first

    visit project_path(project)

    assert_selector ".tour__card", text: Ui::TourComponent::DEVLOG_STEPS.first[:title]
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

    (steps.size - 1).times { next_step }

    assert_selector ".tour__card", text: "#{steps.size} OF #{steps.size}"

    next_step "Done"

    assert_no_selector ".tour"
    assert_not_nil @maker.reload.tour_seen_at

    assert_selector ".quests__task--done", text: "Complete the tutorial"
  end

  test "each line types out and Next appears once it is done or skipped" do
    visit overview_path

    assert_selector ".tour--typing"
    assert_no_selector ".tour__card button", text: "Next"
    screenshot "41-tour-typing"

    find("#tour-title").click

    assert_no_selector ".tour--typing"
    assert_selector ".tour__card", text: first_step[:body]
    assert_selector ".tour__card button", text: "Next"
    screenshot "42-tour-typed"

    click_on "Next"

    assert_selector ".tour__card", text: steps[1][:title]
    assert_selector ".tour__card button", text: "Next", wait: 5
    assert_selector ".tour__card", text: steps[1][:body]
  end

  private

  def next_step(label = "Next")
    find("#tour-title").click
    click_on label
  end
end
