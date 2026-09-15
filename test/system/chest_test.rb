require "application_system_test_case"

class ChestTest < ApplicationSystemTestCase
  test "a review notification opens the chest, and the chest can be skipped next time" do
    project = create_shipped_project
    project.approve!(reviewer: create_reviewer, message: "Good.", justification: nil, high_quality: true)
    sign_in_as(project.user)
    visit overview_path

    find("button[aria-label^='Notifications']").click
    find(".alerts__item", text: /approved/).click

    assert_selector ".chest-modal[role=dialog]", visible: :visible
    assert_selector ".chest.is-open", wait: 5
    assert_selector ".chest__reward.is-out", text: /gem/, wait: 5
    assert_selector ".chest__after", visible: :visible, wait: 5

    check "chest_skip"
    assert_equal "off", page.evaluate_script("localStorage.getItem('keep:chest')")
    click_button "Close"
    assert_no_selector ".chest-modal", visible: :visible
    assert_selector ".alerts__item:focus", visible: :all

    find(".alerts__item", text: /approved/).click
    assert_selector ".chest-modal[role=dialog]", visible: :visible
    assert_selector ".chest__after", visible: :visible, wait: 5
    find(".chest-modal").send_keys(:escape)
    assert_no_selector ".chest-modal", visible: :visible
  end
end
