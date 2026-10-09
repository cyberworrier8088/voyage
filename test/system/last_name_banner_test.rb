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
    assert_no_selector "dialog[open]"
    screenshot "last-name-banner"

    click_button "Why?"

    assert_selector "dialog[open]", text: /real last name/i
    assert page.evaluate_script("document.querySelector('#last-name-dialog').matches(':modal')")
    screenshot "last-name-dialog"

    click_button "Close"

    assert_no_selector "dialog[open]"
    assert_equal "Why?", page.evaluate_script("document.activeElement.textContent")
  end
end
