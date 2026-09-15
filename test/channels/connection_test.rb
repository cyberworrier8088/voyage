# frozen_string_literal: true

require "test_helper"

class ConnectionTest < ActionCable::Connection::TestCase
  tests ApplicationCable::Connection

  test "a signed-in session connects as its user" do
    user = create_veteran(name: "Ash", email: "ash@example.com", username: "ash")
    connect session: { user_id: user.id }
    assert_equal user, connection.current_user
  end

  test "a stranger is turned away" do
    assert_reject_connection { connect }
  end

  test "a suspended account is turned away too" do
    user = create_veteran(name: "Ash", email: "ash@example.com", username: "ash")
    user.update!(suspended_at: Time.current)
    assert_reject_connection { connect session: { user_id: user.id } }
  end
end
