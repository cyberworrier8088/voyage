# frozen_string_literal: true

require "application_system_test_case"

class ProfileCircuitTest < ApplicationSystemTestCase
  test "the circuit card sits in the side column and opens the journal's circuit sheet" do
    owner = create_user(username: "phthallo", name: "Ph")
    create_circuit(owner, create_user(username: "elderbug"))
    sign_in_as(owner)
    visit profile_path("phthallo")

    within("[data-testid=profile-circuit]") do
      assert_text "The Night Shift"
      assert_link "@elderbug"
    end
    assert_selector ".profile__aside [data-testid=profile-circuit]"
    screenshot "profile-circuit"

    within("[data-testid=profile-circuit]") { click_on "Open" }
    assert_selector ".home-book.is-open"
  end
end
