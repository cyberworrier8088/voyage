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
    assert_selector ".tour__card", text: Ui::TourComponent::TUTORIAL_FORM_STEPS.last[:title]
    click_on "Create project"

    assert_selector ".tour__card", text: Ui::TourComponent::TUTORIAL_SHOW_STEPS.sole[:body]
    assert_no_selector ".tour__card button", text: "Skip"
    assert_no_selector ".tour__card button", text: "Next"

    find(".band__logo").click
    find(".dock__item--shop").click
    assert_selector ".tour__card", text: Ui::TourComponent::TUTORIAL_SHOW_STEPS.last[:title]
    assert_current_path project_path(maker.projects.last)
    screenshot("tour-held-step-blocks-page")

    visit overview_path
    assert_selector ".overview h2", text: "My voyage"
    assert_selector ".tour__card", text: first_step[:title]
  end

  test "the tutorial form can be finished without connecting Hackatime" do
    maker = create_user(name: "Tiso", email: "tiso@example.com", slack_id: "U0TISO", tour_seen_at: nil)
    sign_in_as(maker)

    visit new_project_path
    fill_in "Title", with: "Practice project"
    fill_in "Description", with: "A page about me."
    next_step

    assert_selector ".tour__card", text: "It's optional, but you'll need it later!"
    find("#tour-title").click
    assert_selector ".tour__card [data-tour-target='skip']", text: "Skip"
    assert_selector ".tour__card button", text: "Next"
    screenshot("tour-hackatime-step-optional")

    next_step
    assert_selector ".tour__card", text: Ui::TourComponent::TUTORIAL_FORM_STEPS.last[:title]
    click_on "Create project"

    assert_selector ".tour__card", text: Ui::TourComponent::TUTORIAL_SHOW_STEPS.first[:title]
    assert maker.projects.sole.tutorial?
  end

  test "Escape on the tutorial form ships the practice project and skips to the shop" do
    maker = create_user(name: "Zote", email: "zote@example.com", slack_id: "U0ZOTE", tour_seen_at: nil)
    sign_in_as(maker)

    visit new_project_path
    assert_selector ".tour__card", text: Ui::TourComponent::TUTORIAL_FORM_STEPS.first[:title]
    page.driver.browser.action.send_keys(:escape).perform

    assert_current_path shop_path
    assert maker.projects.sole.approved?
    assert maker.reload.tutorial_reward_available?
    screenshot("tour-escape-skips-to-shop")
  end

  test "the shipped practice project points at Shop once, then the shop points at Buy stickers" do
    stickers = create_tutorial_reward
    prize = ShopItem.create!(name: "Holographic poster", kind: :fun, tier: :micro, gem_cost: 1)
    prize.shop_item_regions.create!(region: :usa, hours: 6)
    maker = create_user(name: "Myla", email: "myla@example.com", slack_id: "U0MYLA", tour_seen_at: nil,
                        address_line_1: "1 Crossroads Way", country: "US")
    sign_in_as(maker)
    visit new_project_path
    assert_selector ".tour__card", text: Ui::TourComponent::TUTORIAL_FORM_STEPS.first[:title]
    page.driver.browser.action.send_keys(:escape).perform
    assert_current_path shop_path

    visit project_path(maker.projects.sole)
    assert_selector ".tour__card", text: Ui::TourComponent::TUTORIAL_DONE_STEPS.sole[:body]
    assert_no_selector ".tour__card button", text: "Next"
    find("#tour-title").click
    screenshot("tour-tutorial-done-points-at-shop")
    find(".dock__item--shop").click

    assert_selector ".tour__card", text: Ui::TourComponent::SHOP_STEPS.first[:body]
    next_step
    assert_selector ".tour__card", text: "Ooh, shiny! You can get gems"
    assert_selector ".tour__card span[aria-hidden] .currency-icon"
    find("#tour-title").click
    screenshot("tour-shop-gems")
    next_step
    assert_selector ".tour__card", text: Ui::TourComponent::SHOP_STEPS.last[:body]
    assert_no_selector ".tour__card button", text: "Next"
    find("#tour-title").click
    screenshot("tour-shop-points-at-buy-stickers")

    find(".tutorial-stickers__buy").click
    assert_current_path shop_item_path(stickers), ignore_query: true
  end

  test "the walk waits for the journal to open before the quest step" do
    sign_in_as_newcomer
    visit overview_path
    2.times { next_step }

    assert_selector ".tour__card", text: journal_step[:body]
    assert_no_button "Next"
    assert_selector ".home-book__cover.is-tour-target"
    screenshot("tour-journal-step")

    find(".home-book__cover").click
    assert_selector ".home-book.is-open"
    assert_selector ".tour__card", text: Ui::TourComponent::FIRST_QUEST_STEP[:body]
    screenshot("tour-quest-step")
  end

  test "clicking anywhere on the page finishes the typed text" do
    visit overview_path
    assert_selector ".tour--typing"

    find("body").click(x: 20, y: 20)

    assert_no_selector ".tour--typing"
    assert_selector ".tour__card", text: first_step[:body]
    screenshot("tour-click-finishes-text")
  end

  test "back from the quest step closes the journal" do
    sign_in_as_newcomer
    visit overview_path
    2.times { next_step }
    find(".home-book__cover").click
    assert_selector ".home-book.is-open"
    assert_selector ".tour__card", text: Ui::TourComponent::FIRST_QUEST_STEP[:body]

    find("#tour-title").click
    click_on "Back"
    assert_selector ".home-book.is-instant:not(.is-open)"
    assert_selector ".tour__card", text: journal_step[:body]
    screenshot("tour-back-closes-journal")
  end

  test "a journal step passes with Next when the journal is already open" do
    sign_in_as_newcomer
    visit overview_path(book: "weekly")
    assert_selector ".home-book.is-open"

    2.times do
      find("#tour-title").click
      click_on "Next"
    end
    assert_selector ".tour__card", text: journal_step[:body]
    find("#tour-title").click
    click_on "Next"

    assert_selector ".tour__card", text: Ui::TourComponent::FIRST_QUEST_STEP[:body]
  end

  test "opening the journal ends the walk for someone who already has a project" do
    visit overview_path

    3.times { next_step }

    assert_no_selector ".tour"
    assert_not_nil @maker.reload.tour_seen_at

    assert_selector ".quests__task--done", text: "Complete the tutorial", visible: :all
  end

  test "finishing the walk on another page unlocks the first island on the next map visit" do
    visit overview_path
    assert_selector "[data-region-unlock-target='tour']", visible: :all
    assert_no_selector ".map-alert"

    page.evaluate_async_script(<<~JS)
      const done = arguments[0]
      fetch("/tour", {
        method: "POST",
        headers: { "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content },
        credentials: "same-origin"
      }).then(() => done())
    JS

    visit overview_path
    assert_selector "[data-region-unlock-target='overlay'].is-opening", visible: :all
    # Saved directly: `screenshot` waits for animations to end, which would miss the unlock.
    page.save_screenshot(Rails.root.join("tmp/screenshots/tour-finish-unlock.png"))
    assert_no_selector "[data-region-unlock-target='overlay']", visible: :all, wait: 5
    assert_selector ".map-alert"
    screenshot("tour-finish-marker")

    visit overview_path
    assert_no_selector "[data-region-unlock-target='overlay']", visible: :all
    assert_selector ".map-alert"
  end

  test "skip on the home walk carries on to the projects page" do
    skipper = create_user(name: "Skipper", email: "skipper@example.com", slack_id: "U0SKIPPER", tour_seen_at: nil)
    sign_in_as(skipper)
    visit overview_path
    assert_selector ".tour__card", text: first_step[:title]
    find("#tour-title").click
    click_on "Skip"

    assert_current_path projects_path
    assert_selector ".tour__card", text: Ui::TourComponent::PROJECTS_STEPS.first[:title]
  end

  test "leaving the walk halfway keeps the first island locked until the walk ends" do
    visit overview_path
    next_step
    visit projects_path
    visit overview_path

    assert_selector ".tour__card", text: first_step[:title]
    assert_selector "[data-region-unlock-target='tour']:not(.is-opening)", visible: :all
    assert_no_selector ".map-alert"
    screenshot("tour-first-island-locked")
  end

  private

  def next_step(label = "Next")
    find("#tour-title").click
    return find(".home-book__cover").click if has_css?(".home-book__cover.is-tour-target", wait: 0)

    click_on label
  end

  def journal_step = steps.find { |step| step[:await_journal] }

  def sign_in_as_newcomer
    sign_in_as(create_user(name: "Quirrel", email: "quirrel@example.com", slack_id: "U0QUIRREL", tour_seen_at: nil))
  end
end
