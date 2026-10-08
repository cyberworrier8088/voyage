# frozen_string_literal: true

require "application_system_test_case"

class HomeBookTest < ApplicationSystemTestCase
  setup do
    @maker = create_veteran(name: "Cornifer", email: "cornifer@example.com", slack_id: "U0MAPMAKER")
    create_project(user: @maker)
    sign_in_as(@maker)
  end

  test "the journal starts closed in the corner, opens, and turns to each tab" do
    visit overview_path

    assert_selector ".overview--explored"
    assert_selector ".emote-bar", visible: :visible
    assert_selector ".home-book:not(.is-open)"
    assert_selector ".home-book__cover[aria-expanded=false]"
    assert page.evaluate_script("document.querySelector('.home-book__spread').inert")
    screenshot "home-book-closed"

    find(".home-book__cover").click

    assert_selector ".home-book.is-open"
    assert_selector ".home-book__cover[aria-expanded=true]"
    assert_selector "#home-book-page-home h1", text: "Your voyage"
    assert_selector "#home-book-page-home", text: "Welcome back"
    assert_selector "#home-book-page-home .quests__task", visible: :visible
    assert_equal "home-book-tab-home", page.evaluate_script("document.activeElement.id")
    assert_no_selector ".emote-bar", visible: :visible
    assert_selector ".home-book-backdrop", style: { "opacity" => "1" }, visible: :all
    screenshot "home-book-open"

    find("[role=tab]", text: "Home").send_keys(:down)

    assert_selector "[role=tab][aria-selected=true]", text: "Weekly"
    assert_selector "#home-book-page-weekly .quests__task", visible: :visible

    find("[role=tab]", text: "Weekly").send_keys(:down)

    assert_selector "[role=tab][aria-selected=true]", text: "Activity"
    assert_selector "#home-book-page-activity .noticeboard", visible: :visible
    assert_no_selector "#home-book-page-home", visible: :visible
    screenshot "home-book-activity"

    find("[role=tab]", text: "Activity").send_keys(:escape)

    assert_selector ".home-book:not(.is-open)"
    assert page.evaluate_script("document.activeElement.matches('.home-book__cover')")
  end

  test "the open page is kept in the address, and a click on the map closes the journal" do
    visit overview_path(book: "home")

    assert_selector ".home-book.is-open"
    assert_selector "[role=tab][aria-selected=true]", text: "Home"
    assert_selector "#home-book-page-home .quests__task", visible: :visible

    click_on "Activity"

    assert_equal "/home?book=activity", URI(current_url).request_uri

    page.driver.browser.action.move_to_location(1340, 600).click.perform

    assert_selector ".home-book:not(.is-open)"
    assert_no_selector ".map-panel", visible: :visible
    assert_equal "/home", URI(current_url).request_uri
    assert_selector ".home-book-backdrop", style: { "pointer-events" => "none" }
    screenshot "home-book-closed-by-map"

    visit overview_path(book: "nonsense")

    assert_selector ".home-book:not(.is-open)"
    assert_equal "/home", URI(current_url).request_uri
  end

  test "the circuit lives on its own journal page and the old address opens it" do
    visit overview_path
    find(".home-book__cover").click
    click_on "Circuit"

    assert_equal "/home?book=circuit", URI(current_url).request_uri
    assert_selector "#home-book-page-circuit .circuit-sky", visible: :visible
    assert_field "Circuit name"
    assert_no_selector ".sidebar a", text: "Circuit"
    screenshot "home-book-circuit"

    visit circuit_path

    assert_equal "/home?book=circuit", URI(current_url).request_uri
    assert_selector ".home-book.is-open"
    assert_selector "[role=tab][aria-selected=true]", text: "Circuit"
  end

  test "the tour opens the journal to the page it points at" do
    @maker.update!(tour_seen_at: nil)
    visit overview_path

    target = Ui::TourComponent::HOME_STEPS.index { |step| step[:target] == ".noticeboard" }
    page.execute_script(<<~JS, target)
      const tour = window.Stimulus.getControllerForElementAndIdentifier(document.querySelector(".tour"), "tour")
      tour.move(arguments[0])
    JS

    assert_selector ".home-book.is-open"
    assert_selector "[role=tab][aria-selected=true]", text: "Activity"
    assert_selector "#home-book-page-activity .noticeboard", visible: :visible
    screenshot "home-book-tour"
  end
end
