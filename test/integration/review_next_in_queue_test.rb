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

  test "skipping follows the reviewer's sort, not the oldest waiting" do
    oldest_small = queued("Old Small", hours: 1, shipped: 3.days.ago)
    biggest = queued("Biggest", hours: 9, shipped: 1.day.ago)
    middle = queued("Middle", hours: 4, shipped: 2.days.ago)
    sign_in_as create_reviewer

    post review_project_skip_path(biggest, sort: "most_hours")

    assert_redirected_to review_project_path(middle, sort: "most_hours")

    post review_project_skip_path(middle, sort: "most_hours")

    assert_redirected_to review_project_path(oldest_small, sort: "most_hours")

    post review_project_skip_path(oldest_small, sort: "most_hours")

    assert_redirected_to review_project_path(biggest, sort: "most_hours")
  end

  test "rejecting with open next goes to the one after it, not back to a skipped one" do
    first = queued("First", hours: 1, shipped: 3.days.ago)
    second = queued("Second", hours: 1, shipped: 2.days.ago)
    third = queued("Third", hours: 1, shipped: 1.day.ago)
    sign_in_as create_reviewer

    post review_project_skip_path(first)
    assert_redirected_to review_project_path(second)

    post review_project_decision_path(second), params: { open_next: "1",
                                                         review_decision: { verdict: "reject", message: "The demo is down." } }
    assert_predicate second.reload, :rejected?
    assert_redirected_to review_project_path(third)

    post review_project_skip_path(third)
    assert_redirected_to review_project_path(first)
  end

  test "with nothing left under the filters, the reviewer goes back to the filtered queue" do
    only = create_shipped_project(title: "Mantis Claw", project_type: :hardware)
    create_shipped_project(title: "Web Thing", project_type: :software)
    sign_in_as create_reviewer

    post review_project_skip_path(only, type: "hardware")

    assert_redirected_to review_root_path(type: "hardware")
    assert_equal "Nothing else is waiting.", flash[:notice]
  end

  private

  def queued(title, hours:, shipped:)
    project = create_shipped_project(title: title)
    project.hackatime_links.create!(hackatime_project_name: title.parameterize, counted_seconds: hours * 3600)
    project.update_column(:shipped_at, shipped)
    project
  end
end
