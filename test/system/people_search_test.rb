# frozen_string_literal: true

require "application_system_test_case"

class PeopleSearchSystemTest < ApplicationSystemTestCase
  setup do
    hornet = create_user(username: "hornet")
    create_project(user: hornet, title: "Hornet needle tracker", status: :submitted)
    create_project(user: hornet, title: "Hornet silk map", status: :draft)
    @member = create_veteran(name: "Ash", email: "ash@example.com", username: "ash")
  end

  test "the search button finds a member and Enter opens their profile" do
    sign_in_as @member
    visit feed_path

    { 1440 => 900, 390 => 844 }.each do |width, height|
      page.current_window.resize_to(width, height)
      %w[light dark].each do |theme|
        execute_script("document.cookie = 'theme=#{theme}; path=/'")
        visit feed_path
        assert_equal theme, evaluate_script("document.documentElement.getAttribute('data-theme')")
        screenshot "people_search/top-bar-#{width}-#{theme}"

        click_on "Search"
        find(".palette__input").send_keys("horn")
        assert_selector ".palette__row", text: "Hornet needle tracker"
        assert_selector ".palette__row .chip", text: "Draft"
        screenshot "people_search/palette-#{width}-#{theme}"
        find(".palette__input").send_keys(:escape)
        assert_no_selector ".palette", visible: :visible
      end
    end

    click_on "Search"
    find(".palette__input").send_keys("horn")
    assert_selector ".palette__row[aria-selected='true']", text: "@hornet"
    find(".palette__input").send_keys(:enter)
    assert_current_path profile_path("hornet")
  end

  test "typing T in the palette on the home map doesn't open map chat" do
    sign_in_as @member
    visit overview_path
    assert_selector ".overview__stage"
    hover_over_map

    click_on "Search"
    input = find(".palette__input")
    input.send_keys("t")
    assert_equal "t", input.value
    assert_no_selector ".map-chat__input", visible: :visible

    input.send_keys(:escape)
    assert_no_selector ".palette", visible: :visible
    hover_over_map
    page.driver.browser.switch_to.active_element.send_keys("t")
    assert_selector ".map-chat__input", visible: :visible
  end

  private

  def hover_over_map
    page.execute_script(<<~JS)
      const stage = document.querySelector('.overview__stage')
      const box = stage.getBoundingClientRect()
      stage.dispatchEvent(new PointerEvent('pointermove', {
        clientX: box.left + box.width / 2, clientY: box.top + box.height / 2, bubbles: true, pointerType: 'mouse'
      }))
    JS
  end
end
