# frozen_string_literal: true

require "application_system_test_case"

class ReviewerCommentTest < ApplicationSystemTestCase
  test "a member reads a reviewer's comment on their project page from the bell" do
    project = create_shipped_project
    reviewer = create_reviewer
    project.events.create!(actor: reviewer, kind: :commented, visibility: :shared,
                           body: "Which platforms did you test on?")
    Notices.unified_message(project.user, text: "Which platforms did you test on?", project: project,
                            to_reviewer: false)
    sign_in_as project.user

    visit project_path(project)
    assert_text "left a comment"
    assert_text "Which platforms did you test on?"
    screenshot "reviewer_comment_on_project"
  end
end
