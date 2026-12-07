# frozen_string_literal: true

require "test_helper"

class ConnectionTest < ActionCable::Connection::TestCase
  tests ApplicationCable::Connection

  test "a stranger is turned away" do
    assert_reject_connection { connect }
  end

  test "a suspended account is turned away too" do
    user = create_veteran(name: "Ash", email: "ash@example.com", username: "ash")
    user.update!(suspended_at: Time.current)
    assert_reject_connection { connect session: { user_id: user.id } }
  end

  test "in the RSVP stage only an admin connects" do
    Setting.current.update!(launch_stage: "rsvp")
    member = create_user
    admin = create_user(admin: true)

    assert_reject_connection { connect session: { user_id: member.id } }

    connect session: { user_id: admin.id }
    assert_equal admin, connection.current_user
  end
end
