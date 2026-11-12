# frozen_string_literal: true

require "application_system_test_case"

class TourSystemTest < ApplicationSystemTestCase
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
    assert_selector ".overview h1", text: "My voyage"
    assert_selector ".tour__card", text: first_step[:title]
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
