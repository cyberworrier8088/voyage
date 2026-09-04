# frozen_string_literal: true

require "application_system_test_case"

class LastNameBannerTest < ApplicationSystemTestCase
  setup do
    @maker = create_user(name: "Cornifer", first_name: "Cornifer", last_name: "M", username: "cornifer")
    sign_in_as @maker
  end

  test "the banner opens the explanation and closes it again" do
    visit projects_path

    assert_selector ".verify-banner", text: /single letter/i
    assert_no_selector "[role=dialog]"
    screenshot "last-name-banner"

    click_button "Why?"

    assert_selector "[role=dialog][aria-modal=true]", text: /real last name/i
    assert page.evaluate_script("document.querySelector('main').inert")
    screenshot "last-name-dialog"

    click_button "Close"

    assert_no_selector "[role=dialog]"
    assert_not page.evaluate_script("document.querySelector('main').inert")
    assert_equal "Why?", page.evaluate_script("document.activeElement.textContent")
  end
end
