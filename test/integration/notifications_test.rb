# frozen_string_literal: true

require "test_helper"

class NotificationsTest < ActionDispatch::IntegrationTest
  test "a review leaves a notification with the reward behind it" do
    project = create_shipped_project
    project.approve!(reviewer: create_reviewer, message: "Good.", justification: nil, high_quality: true)

    note = project.user.notifications.review.last
    assert note
    assert_match(/approved/, note.title)
    assert_equal "approved", note.payload["verdict"]
    assert note.payload["gem"]
    assert_equal project_path(project), note.path
  end

  test "a rejection leaves a notification too, with the reason" do
    project = create_shipped_project
    project.reject!(reviewer: create_reviewer, reason: "Nearly there.")

    note = project.user.notifications.review.last
    assert_equal "rejected", note.payload["verdict"]
    assert_equal "Nearly there.", note.body
  end

  test "a comment on someone's page notifies them, and your own page stays quiet" do
    owner = create_veteran(name: "Cornifer", email: "cornifer@example.com", username: "cornifer")
    visitor = create_veteran(name: "Quirrel", email: "quirrel@example.com", username: "quirrel")

    sign_in_as(visitor)
    post profile_comments_path(username: "cornifer"), params: { body: "Nice map." }
    note = owner.notifications.comment.last
    assert note
    assert_match(/quirrel/, note.title)
    assert_match(/#profile_comment_\d+\z/, note.path)

    sign_in_as(owner)
    post profile_comments_path(username: "cornifer"), params: { body: "Talking to myself." }
    assert_equal 1, owner.notifications.count
  end

  test "a comment on your own project stays quiet, and only your own rows are marked read" do
    owner = create_veteran(name: "Cornifer", email: "cornifer@example.com", username: "cornifer")
    project = create_shipped_project(user: owner)
    other = create_veteran(name: "Quirrel", email: "quirrel@example.com", username: "quirrel")
    Notification.record!(user: other, kind: :streak, title: "Your 2-day streak is at risk", path: "/home")

    sign_in_as(owner)
    post project_comments_path(username: owner.username, project_id: project.id), params: { body: "Note to self." }
    assert_equal 0, owner.notifications.count

    post read_notifications_path
    assert_equal 1, other.notifications.unread.count
  end

  test "a row whose project was taken down is not shown" do
    project = create_shipped_project
    project.approve!(reviewer: create_reviewer, message: "Good.", justification: nil)
    project.update_columns(deleted_at: Time.current)
    sign_in_as(project.user)

    get overview_path
    assert_select ".alerts__item", count: 0
  end

  test "the corner counts unread notifications and a visit to the panel clears them" do
    owner = create_veteran(name: "Cornifer", email: "cornifer@example.com", username: "cornifer")
    Notification.record!(user: owner, kind: :streak, title: "Your 3-day streak is at risk", path: "/home")
    sign_in_as(owner)

    get overview_path
    assert_select ".notice-count", text: "1"
    assert_select ".alerts__item--unread .alerts__title", text: /streak is at risk/
    assert_select "button[aria-label=?]", "Notifications, 1 unread"

    post read_notifications_path
    assert_response :no_content
    get overview_path
    assert_select ".notice-count[hidden]"
    assert_select ".alerts__item--unread", count: 0
  end
end
