# frozen_string_literal: true

require "test_helper"

class CollapseEarlierCommentsTest < ActionDispatch::IntegrationTest
  test "a project page folds all but the latest comments on a devlog" do
    owner = create_user(username: "welsey")
    devlog = create_devlog(create_project(user: owner))
    5.times { |i| DevlogComment.create!(devlog: devlog, author: owner, body: "note #{i}", created_at: (5 - i).hours.ago) }
    sign_in_as(create_user)

    get project_path(devlog.project)

    assert_response :success
    assert_select "details.comment-earlier summary", text: "Show 2 earlier comments"
    assert_select "details.comment-earlier .comment", count: 2
    assert_select "details.comment-earlier .comment:first-child", text: /note 0/
    assert_select ".comment-earlier + .comment-list > .comment", count: 3
    assert_select ".comment-earlier + .comment-list > .comment:last-child", text: /note 4/
    assert_select ".comment-earlier + .comment-list + form.comment-form"

    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/collapse_earlier_comments.html"), response.body)
  end
end
