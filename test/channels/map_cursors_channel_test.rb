# frozen_string_literal: true

require "test_helper"

class MapCursorsChannelTest < ActionCable::Channel::TestCase
  setup do
    @user = create_veteran(name: "Ash", email: "ash@example.com", username: "ash")
    stub_connection current_user: @user
    subscribe
  end

  def last_sent = JSON.parse(broadcasts(MapCursorsChannel::STREAM).last)

  test "subscribing streams the room and tells the client its own tag" do
    assert subscription.confirmed?
    assert_has_stream MapCursorsChannel::STREAM
    assert_equal "you", transmissions.last["type"]
    assert transmissions.last["id"].present?
  end

  test "a move is rebroadcast as fractions with the sender's name and face" do
    assert_broadcasts(MapCursorsChannel::STREAM, 1) { perform :move, x: 0.25, y: 0.5, pointer: "mouse" }
    sent = last_sent
    assert_equal "move", sent["type"]
    assert_equal "@ash", sent["name"]
    assert_equal @user.portrait_url, sent["portrait"]
    assert_equal 0.25, sent["x"]
  end

  test "a move outside the map, or faster than the channel allows, is dropped" do
    assert_no_broadcasts(MapCursorsChannel::STREAM) { perform :move, x: 1.5, y: 0.5 }
    freeze_time do
      assert_broadcasts(MapCursorsChannel::STREAM, 1) do
        perform :move, x: 0.1, y: 0.1
        perform :move, x: 0.2, y: 0.2
      end
    end
  end

  test "a reaction needs a real index and waits out its cooldown" do
    assert_no_broadcasts(MapCursorsChannel::STREAM) { perform :emote, index: 9, x: 0.5, y: 0.5 }
    freeze_time do
      assert_broadcasts(MapCursorsChannel::STREAM, 1) do
        perform :emote, index: 1, x: 0.5, y: 0.5
        perform :emote, index: 2, x: 0.5, y: 0.5
      end
    end
    assert_equal MapParty.emotes[1][:url], last_sent["emote"]
  end

  test "hello asks the room to re-send, once every few seconds at most" do
    freeze_time do
      assert_broadcasts(MapCursorsChannel::STREAM, 1) do
        perform :hello
        perform :hello
      end
    end
    assert_equal "join", last_sent["type"]
  end

  test "leaving tells the room" do
    assert_broadcasts(MapCursorsChannel::STREAM, 1) { unsubscribe }
    assert_equal "leave", last_sent["type"]
  end
end
