# frozen_string_literal: true

require "test_helper"

class ReviewHidePracticeTest < ActionDispatch::IntegrationTest
  test "the review lists leave out practice projects still using the default title and description" do
    reviewer = create_reviewer
    unedited = create_tutorial_project(create_user)
    renamed = create_tutorial_project(create_user, finished: false)
    renamed.update!(title: "Renamed Practice")
    renamed.finish_tutorial!(actor: renamed.user)
    release_project(create_project(title: "Real One"), reviewer: reviewer)
    sign_in_as reviewer

    get review_root_path(list: "approved", view: "list")
    assert_response :success
    assert_includes response.body, "Real One"
    assert_includes response.body, "Renamed Practice"
    assert_not_includes response.body, Project::TUTORIAL_FIELDS[:title]
    assert_select ".stat-filter.is-current strong", text: "2"
    File.write(Rails.root.join("tmp/screenshots/review_hide_practice.html"), response.body)

    get review_project_path(unedited)
    assert_response :success
  end
end
