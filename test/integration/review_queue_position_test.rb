# frozen_string_literal: true

require "test_helper"

class ReviewQueuePositionTest < ActionDispatch::IntegrationTest
  test "an owner waiting on review sees their place in the queue and the typical wait" do
    done = travel_to(3.days.ago) { create_shipped_project }
    travel_to(1.day.ago) { done.approve!(reviewer: create_reviewer, message: "Good.", justification: nil) }
    travel_to(2.hours.ago) { create_shipped_project }
    flagged = travel_to(90.minutes.ago) { create_shipped_project }
    flagged.update_columns(flagged_at: Time.current)
    mine = travel_to(1.hour.ago) { create_shipped_project }

    sign_in_as(mine.user)
    get project_path(mine)

    assert_select ".project-head .chip", text: "In review, 2nd in queue"
    assert_select ".review-queue", text: "Reviews usually take about 2 days right now."
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/review_queue_position.html"), response.body)

    sign_in_as(flagged.user)
    get project_path(flagged)
    assert_select ".project-head .chip", text: "In review"
    assert_select ".review-queue", text: "Reviews usually take about 2 days right now."
  end
end
