# frozen_string_literal: true

require "application_system_test_case"

class HomeBookTest < ApplicationSystemTestCase
  setup do
    @maker = create_veteran(name: "Cornifer", email: "cornifer@example.com", slack_id: "U0MAPMAKER")
    create_project(user: @maker)
    sign_in_as(@maker)
  end

  test "the open page is kept in the address, and a click on the map closes the journal" do
    visit overview_path(book: "home")

    assert_selector ".home-book.is-open"
    assert_selector "[role=tab][aria-selected=true]", text: "Home"
    assert_selector "#home-book-page-home .quests__task", visible: :visible

    click_on "Weekly"

    assert_equal "/home?book=weekly", URI(current_url).request_uri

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

  test "the activity and circuit sheets slide out right of the journal on open and back in on close" do
    visit overview_path
    assert_selector ".home-book__cover", text: "My Voyage Journal"
    assert_selector ".home-book__cover", text: "by @#{@maker.username}" if @maker.username.present?
    screenshot "home-book-cover"
    find(".home-book__cover").click
    page.execute_script(<<~JS)
      document.querySelectorAll(".home-book__sheet").forEach((sheet) => sheet.getAnimations().forEach((a) => { a.pause(); a.currentTime = 820 }))
    JS
    screenshot "home-book-sheets-sliding"
    page.execute_script(%(document.querySelectorAll(".home-book__sheet").forEach((sheet) => sheet.getAnimations().forEach((a) => a.play()))))

    assert_no_selector ".home-book__tab--sheet", visible: :visible
    assert_selector "#home-book-page-activity .noticeboard", visible: :visible
    assert_field "Circuit name"
    sleep 0.8
    screenshot "home-book-sheets-out"
    boxes = page.evaluate_script(<<~JS)
      (() => {
        const box = (id) => document.getElementById(id).getBoundingClientRect()
        const tabs = document.querySelector(".home-book__tabs").getBoundingClientRect()
        return { tabsRight: tabs.right, width: innerWidth,
                 activity: box("home-book-page-activity"), circuit: box("home-book-page-circuit") }
      })()
    JS
    %w[activity circuit].each do |key|
      assert_operator boxes[key]["left"], :>, boxes["tabsRight"], "#{key} sheet overlaps the journal"
      assert_operator boxes[key]["right"], :<, boxes["width"], "#{key} sheet runs off screen"
    end
    assert_operator boxes["activity"]["bottom"], :<, boxes["circuit"]["top"] + 20

    click_on "Weekly"
    assert_selector "#home-book-page-activity .noticeboard", visible: :visible
    assert_papers_fit
    find("[role=tab]", text: "Join").click
    assert_field "Join code"
    assert_papers_fit

    find(".home-book__ribbon").click
    assert_selector ".home-book:not(.is-open)"
    assert page.evaluate_script("document.getElementById('home-book-page-circuit').inert")
    sleep 1.2
    screenshot "home-book-sheets-tucked"
  end

  test "every circuit tab fits on the circuit sheet without scrolling" do
    create_circuit(@maker, connected_user(name: "Bex", username: "bex"))
    visit overview_path(book: "home")

    within("#home-book-page-circuit") do
      assert_selector "[role=tab]", text: "History"
      all("[role=tab]").map(&:text).each do |name|
        find("[role=tab]", text: name).click
        assert_selector "[role=tab][aria-selected=true]", text: name
        assert_papers_fit
      end
      find("[role=tab]", text: "Ring").click
    end
    screenshot "home-book-sheets-circuit"

    find("#home-book-page-circuit .hint__button").click
    assert_selector "#home-book-page-circuit .hint__bubble", visible: :visible
    sleep 0.3
    shown = page.evaluate_script(<<~JS)
      (() => {
        const bubble = document.querySelector("#home-book-page-circuit .hint__bubble").getBoundingClientRect()
        return [ [bubble.left + 24, bubble.top + 24], [bubble.right - 24, bubble.bottom - 24] ]
          .every(([x, y]) => document.elementFromPoint(x, y)?.closest(".hint__bubble"))
      })()
    JS
    assert shown, "the circuit hint bubble is cut off"
    screenshot "home-book-circuit-hint"
  end

  test "below 64rem each sheet is a tab that slides over the open page" do
    page.current_window.resize_to(900, 1000)
    visit overview_path(book: "weekly")
    assert_selector ".home-book.is-open"

    click_on "Circuit"
    sliding = page.evaluate_script(<<~JS)
      document.getElementById("home-book-page-circuit").getAnimations().map((a) => { a.pause(); a.currentTime = 280; return a }).length
    JS
    assert_equal 1, sliding
    screenshot "home-book-circuit-sliding"
    page.execute_script(%(document.getElementById("home-book-page-circuit").getAnimations().forEach((a) => a.play())))

    assert_field "Circuit name"
    assert_selector "#home-book-page-weekly", visible: :visible
    assert page.evaluate_script("document.getElementById('home-book-page-weekly').inert")
    assert_equal "/home?book=circuit", URI(current_url).request_uri
    sleep 0.6
    screenshot "home-book-circuit-out"

    click_on "Activity"

    assert_no_selector "#home-book-page-circuit", visible: :visible
    assert_selector "#home-book-page-activity", visible: :visible
    assert_selector "#home-book-page-weekly", visible: :visible

    visit overview_path(book: "circuit")

    assert_field "Circuit name"
    assert_selector "#home-book-page-home", visible: :visible
    screenshot "home-book-circuit-direct"
  end

  private

  def assert_papers_fit
    overflow = page.evaluate_script(<<~JS)
      [...document.querySelectorAll(".home-book__paper")].map((paper) => {
        const content = paper.firstElementChild
        return content.offsetTop + content.offsetHeight - paper.clientHeight
      })
    JS
    assert overflow.all? { |px| px <= 1 }, "a sheet's content overflows by #{overflow.inspect}px"
  end
end
