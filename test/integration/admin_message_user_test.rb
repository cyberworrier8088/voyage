# frozen_string_literal: true

require "test_helper"

class AdminMessageUserTest < ActionDispatch::IntegrationTest
  test "an admin sends one member a message that lands in their bell and is logged" do
    admin = create_user(admin: true, name: "Elderbug")
    member = create_user(name: "Zote")
    sign_in_as admin

    post message_admin_user_path(member), params: { message: "   " }
    assert_redirected_to admin_user_path(member)
    assert_empty member.notifications

    post message_admin_user_path(member), params: { message: "Your address is missing a postcode. Fix it in settings?" }
    assert_redirected_to admin_user_path(member)
    note = member.notifications.sole
    assert_equal "message", note.kind
    assert_equal "Elderbug from the team sent you a message", note.title
    assert_equal "Your address is missing a postcode. Fix it in settings?", note.body
    logged = AdminAction.find_by!(target: member, action: "user.messaged")
    assert_equal "Your address is missing a postcode. Fix it in settings?", logged.details["message"]

    get admin_user_path(member)
    assert_select "textarea[name=message]"

    sign_in_as member
    get notifications_path
    assert_select "body", text: /missing a postcode/
    File.write(Rails.root.join("tmp/screenshots/admin_message_user.html"), response.body)
  end
end
