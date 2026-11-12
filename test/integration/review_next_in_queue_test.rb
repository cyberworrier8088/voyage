# frozen_string_literal: true

require "test_helper"

class ReviewNextInQueueTest < ActionDispatch::IntegrationTest
  test "skipping moves to the next project that matches the reviewer's filters" do
    first_hardware = travel_to(3.hours.ago) { create_shipped_project(title: "Mantis Claw", project_type: :hardware) }
    travel_to(2.hours.ago) { create_shipped_project(title: "Web Thing", project_type: :software) }
    next_hardware = travel_to(1.hour.ago) { create_shipped_project(title: "Crystal Heart", project_type: :hardware) }
    sign_in_as create_reviewer

    get review_project_path(first_hardware, type: "hardware")
    post review_project_skip_path(first_hardware, type: "hardware")

    assert_redirected_to review_project_path(next_hardware, type: "hardware")
    follow_redirect!
    File.write(Rails.root.join("tmp/screenshots/review_next_in_queue.html"), response.body)
  end

  test "with nothing left under the filters, the reviewer goes back to the filtered queue" do
    only = create_shipped_project(title: "Mantis Claw", project_type: :hardware)
    create_shipped_project(title: "Web Thing", project_type: :software)
    sign_in_as create_reviewer

    post review_project_skip_path(only, type: "hardware")

    assert_redirected_to review_root_path(type: "hardware")
    assert_equal "Nothing else is waiting.", flash[:notice]
  end
end
