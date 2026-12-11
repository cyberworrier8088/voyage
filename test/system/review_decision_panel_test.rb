# frozen_string_literal: true

require "application_system_test_case"

class ReviewDecisionPanelTest < ApplicationSystemTestCase
  test "approve stays on screen under a hardware checklist on a laptop-height window" do
    project = create_shipped_project(project_type: :hardware, platforms: [], hackatime_names: %w[board])
    record_ship_hours(project, seconds: 11_160)
    6.times { create_devlog(project) }
    sign_in_as create_reviewer
    page.current_window.resize_to(1440, 740)

    visit review_project_path(project, review_kind: "approve")
    assert_text "Hardware checklist"
    assert_no_field "AI time at a third"
    approve = find(".review-decision").find_button("Approve")
    assert_in_view approve

    execute_script("window.scrollTo(0, 400)")
    assert_in_view approve

    execute_script("window.scrollTo(0, 0); document.querySelector('.review-decision').scrollTop = 10000")
    assert_in_view approve
    screenshot "review-page/decision-hardware"
  end

  private

  def assert_in_view(element)
    bottom = evaluate_script("arguments[0].getBoundingClientRect().bottom", element)
    assert_operator bottom, :<=, evaluate_script("window.innerHeight")
  end
end
