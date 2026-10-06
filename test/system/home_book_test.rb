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
    assert_cover_pokes_out_of_the_corner
    screenshot "home-book-closed"

    find(".home-book__cover").click

    assert_selector ".home-book.is-open"
    assert_selector ".home-book__cover[aria-expanded=true]"
    assert_selector "#home-book-page-home h1", text: "Your voyage"
    assert_selector "#home-book-page-home", text: "Welcome back"
    assert_selector "#home-book-page-home .quests__task", visible: :visible
    assert_equal "home-book-tab-home", page.evaluate_script("document.activeElement.id")
    assert_no_selector ".emote-bar", visible: :visible
    assert_quests_on_the_right_page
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

  test "turning a page keeps the old page on the half the leaf has not covered yet" do
    visit overview_path(book: "home")
    assert_selector "#home-book-page-home .quests__task", visible: :visible

    turning = page.evaluate_script(<<~JS)
      (() => {
        document.querySelector("#home-book-tab-activity").click()
        document.querySelectorAll(".home-book__leaf").forEach((leaf) => leaf.getAnimations().forEach((a) => { a.pause(); a.currentTime = 120 }))
        const home = document.querySelector("#home-book-page-home")
        const activity = document.querySelector("#home-book-page-activity")
        return { homeShown: !home.hidden, homeClip: getComputedStyle(home).clipPath, activityClip: getComputedStyle(activity).clipPath }
      })()
    JS

    assert turning["homeShown"], "the old page vanished as soon as the flip started"
    assert_equal "inset(0px 50% 0px 0px)", turning["homeClip"]
    assert_equal "inset(0px 0px 0px 50%)", turning["activityClip"]
    screenshot "home-book-mid-flip"

    page.execute_script("document.querySelectorAll('.home-book__leaf').forEach((leaf) => leaf.getAnimations().forEach((a) => a.finish()))")

    assert_no_selector "#home-book-page-home", visible: :visible
    assert_no_selector ".home-book__panel.is-leaving", visible: :all
    assert_selector "#home-book-page-activity .noticeboard", visible: :visible
  end

  test "the circuit lives on its own journal page and the old address opens it" do
    visit overview_path
    find(".home-book__cover").click
    click_on "Circuit"

    assert_equal "/home?book=circuit", URI(current_url).request_uri
    assert_selector "#home-book-page-circuit .circuit-sky", visible: :visible
    assert_field "Circuit name"
    assert_no_selector ".sidebar a", text: "Circuit"
    assert_circuit_split_across_the_spine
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

  private

  def assert_quests_on_the_right_page
    sides = page.evaluate_script(<<~JS)
      (() => {
        const spine = document.querySelector(".home-book__pages").getBoundingClientRect()
        const middle = spine.left + spine.width / 2
        return {
          title: document.querySelector("#home-book-page-home h1").getBoundingClientRect().right < middle,
          quests: document.querySelector("#home-book-page-home .quests").getBoundingClientRect().left > middle
        }
      })()
    JS

    assert sides["title"], "the overview should sit on the left page"
    assert sides["quests"], "the quests should sit on the right page"
  end

  def assert_circuit_split_across_the_spine
    sides = page.evaluate_script(<<~JS)
      (() => {
        const spine = document.querySelector(".home-book__pages").getBoundingClientRect()
        const middle = spine.left + spine.width / 2
        return {
          sky: document.querySelector("#home-book-page-circuit .circuit-sky").getBoundingClientRect().right < middle,
          body: document.querySelector("#home-book-page-circuit .circuit-page__body").getBoundingClientRect().left > middle
        }
      })()
    JS

    assert sides["sky"], "the circuit ring should sit on the left page"
    assert sides["body"], "the circuit forms should sit on the right page"
  end

  def assert_cover_pokes_out_of_the_corner
    box = page.evaluate_script(<<~JS)
      (() => {
        const r = document.querySelector(".home-book__cover").getBoundingClientRect()
        return { top: r.top, left: r.left, right: r.right, bottom: r.bottom, w: innerWidth, h: innerHeight }
      })()
    JS

    assert_operator box["bottom"], :>, box["h"], "the closed book should run off the bottom edge"
    assert_operator box["right"], :>, box["w"], "the closed book should run off the right edge"
    assert_operator box["top"], :<, box["h"] - 60, "the closed book should show above the bottom edge"
  end
end
