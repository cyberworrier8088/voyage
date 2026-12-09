# frozen_string_literal: true

require "test_helper"

class ConnectionTest < ActionCable::Connection::TestCase
  include ActionCable::TestHelper

  tests ApplicationCable::Connection

  test "suspending or a Hackatime ban closes the member's open sockets for good" do
    user = create_veteran(name: "Ash", email: "ash@example.com", username: "ash")
    channel = "action_cable/#{user.to_gid_param}"
    disconnect = { "type" => "disconnect", "reconnect" => false }

    assert_broadcast_on(channel, disconnect) { user.suspend! }

    other = create_veteran(name: "Birch", email: "birch@example.com", username: "birch")
    assert_broadcast_on("action_cable/#{other.to_gid_param}", disconnect) do
      other.record_hackatime_trust!(User::HACKATIME_BANNED_LEVEL)
    end

    other.override_hackatime_ban!
    assert_broadcast_on("action_cable/#{other.to_gid_param}", disconnect) { other.clear_hackatime_ban_override! }
  end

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
