# frozen_string_literal: true

require "application_system_test_case"

class CollapseEarlierCommentsSystemTest < ApplicationSystemTestCase
  setup do
    owner = create_user(username: "welsey")
    @devlog = create_devlog(create_project(user: owner))
    @comments = 6.times.map do |i|
      DevlogComment.create!(devlog: @devlog, author: owner, body: "note #{i}", created_at: (6 - i).hours.ago)
    end
    sign_in_as(create_user)
  end

  test "earlier comments stay folded until the toggle is clicked" do
    visit project_path(@devlog.project)

    assert_text "note 5"
    assert_no_text "note 0"
    find("summary", text: "Show 3 earlier comments").click
    assert_text "note 0"
    assert_no_text "Show 3 earlier comments"
    page.save_screenshot(Rails.root.join("tmp/screenshots/collapse_earlier_comments_open.png").to_s)
  end

  test "a link to a folded comment opens the fold" do
    visit project_path(@devlog.project, anchor: "devlog_comment_#{@comments.first.id}")

    assert_selector "#devlog_comment_#{@comments.first.id}", text: "note 0", visible: true
    page.save_screenshot(Rails.root.join("tmp/screenshots/collapse_earlier_comments_anchor.png").to_s)
  end
end
