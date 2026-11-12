# frozen_string_literal: true

require "application_system_test_case"

class ReviewReturnSystemTest < ApplicationSystemTestCase
  test "a reviewer opens a returned review and starts from the old justification" do
    admin = create_user(admin: true, name: "Elderbug")
    reviewer = create_reviewer(name: "Cloth")
    project = create_shipped_project(title: "Mantis Claw")
    project.approve!(reviewer: reviewer, message: "Good.", justification: nil,
                     hours: project.next_hour_review(reviewer: reviewer))
    review = project.reload.hour_reviews.sole
    review.update_column(:technical_features, "Built a thing.")
    ReviewReturn.create!(hour_review: review, requested_by: admin, reason: "Say which commits you checked.")
    sign_in_as reviewer

    visit review_project_path(project)
    assert_text "Say which commits you checked."
    assert_field "Corrected justification", with: "Built a thing."
    screenshot "review_return_form"
  end
end
