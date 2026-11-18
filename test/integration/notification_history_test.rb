# frozen_string_literal: true

require "test_helper"

class NotificationHistoryTest < ActionDispatch::IntegrationTest
  setup do
    @member = create_user(name: "Hornet")
    sign_in_as @member
  end

  test "older notifications stay reachable on a paged history after the bell has marked them read" do
    30.times do |i|
      Notification.record!(user: @member, kind: :coins, title: "You got #{i + 1} coins", path: "/home")
    end
    Notification.where(user: @member).update_all(read_at: 1.day.ago)

    get overview_path
    assert_select "a[href=?]", notifications_path, text: /See all/

    get notifications_path
    assert_response :success
    assert_select "li", text: /You got 30 coins/
    assert_select "a[href=?]", notifications_path(page: 2)

    get notifications_path(page: 2)
    assert_select "li", text: /You got 1 coins/
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/notification_history.html"), response.body)
  end

  test "nobody else's notifications show, and signed-out visitors are sent to sign in" do
    Notification.record!(user: create_user, kind: :coins, title: "Someone else's coins", path: "/home")
    get notifications_path
    assert_select "li", text: /Someone else's coins/, count: 0
    assert_match "No notifications", response.body

    delete sign_out_path
    get notifications_path
    assert_response :redirect
  end
end
