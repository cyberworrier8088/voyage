# frozen_string_literal: true

require "application_system_test_case"

class TourTest < ApplicationSystemTestCase
  def steps = Ui::TourComponent::HOME_STEPS
  def first_step = steps.first

  setup do
    @maker = create_veteran(name: "Cornifer", email: "cornifer@example.com",
                            slack_id: "U0MAPMAKER", tour_seen_at: nil)
    create_project(user: @maker)
    create_published_campaign
    sign_in_as(@maker)
  end

  test "a held step blocks the rest of the page until they act on its target" do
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

    assert_selector ".tour__card", text: Ui::TourComponent::TUTORIAL_SHOW_STEPS.first[:title]

    next_step

    assert_no_selector ".tour__card button", text: "Skip"
    assert_no_selector ".tour__card button", text: "Next"

    find(".band__logo").click
    find(".dock__item--shop").click
    assert_selector ".tour__card", text: Ui::TourComponent::TUTORIAL_SHOW_STEPS.last[:title]
    assert_current_path project_path(maker.projects.last)
    screenshot("tour-held-step-blocks-page")

    visit overview_path
    assert_selector ".overview h1", text: "Your voyage"
    assert_selector ".tour__card", text: first_step[:title]
  end

  test "it walks the home screen once, then never again" do
    visit overview_path

    assert_selector ".tour__card", text: first_step[:title]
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

    next_step "Done"

    assert_no_selector ".tour"
    assert_not_nil @maker.reload.tour_seen_at

    assert_selector ".quests__task--done", text: "Complete the tutorial"
  end

  private

  def next_step(label = "Next")
    find("#tour-title").click
    click_on label
  end
end
