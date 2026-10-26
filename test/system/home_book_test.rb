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
end
