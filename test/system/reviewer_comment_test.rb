# frozen_string_literal: true

require "application_system_test_case"

class ReviewerCommentTest < ApplicationSystemTestCase
  test "a member reads a reviewer's comment on their project page from the bell" do
    project = create_shipped_project
    reviewer = create_reviewer

    using_session(:reviewer) do
      sign_in_as reviewer
      visit review_project_path(project)
      choose "Comment", allow_label_click: true
      fill_in "Comment", with: "Which platforms did you test on?"
      uncheck "Internal"
      click_button "Add comment"
      assert_text "Public comment added."
    end

    sign_in_as project.user
    visit notifications_path
    assert_text "Which platforms did you test on?"

    visit project_path(project)
    assert_text "left a comment"
    assert_text "Which platforms did you test on?"
    screenshot "reviewer_comment_on_project"
  end
end
