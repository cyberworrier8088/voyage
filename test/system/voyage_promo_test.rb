# frozen_string_literal: true

require "application_system_test_case"

class VoyagePromoTest < ApplicationSystemTestCase
  test "signed-out visitors get a pinned promo bar they can dismiss for the session" do
    visit docs_path

    assert_selector ".voyage-promo.is-shown", text: "Built on"
    assert_equal "fixed", page.evaluate_script("getComputedStyle(document.querySelector('.voyage-promo')).position")
    screenshot "voyage-promo"

    click_button "Dismiss banner"
    assert_no_selector ".voyage-promo"

    visit docs_path
    assert_no_selector ".voyage-promo"
    screenshot "voyage-promo-dismissed"
  end
end
