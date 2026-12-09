# frozen_string_literal: true

require "test_helper"

# Ways the cursor list could go wrong: a newcomer missing someone already on the map or seeing
# themselves, a cursor that left (or went quiet) still being handed out, identity resent with every
# move, a tampered client flooding the room faster than the throttle, one member opening many
# subscriptions to get many cursors or a throttle each, or a reaction sent with no cursor to name it.
class MapCursorsChannelTest < ActionCable::Channel::TestCase
  setup do
    MapParty::Roster.clear
    @user = create_veteran(name: "Ash", email: "ash@example.com", username: "ash")
    stub_connection current_user: @user
    subscribe
  end

  teardown { MapParty::Roster.clear }

  def last_sent = JSON.parse(broadcasts(MapCursorsChannel::STREAM).last)

  test "the first move introduces the cursor, later moves carry only the position" do
    freeze_time do
      perform :move, x: 0.1, y: 0.2
      join = last_sent
      assert_equal "join", join["type"]
      assert_equal "@ash", join["name"]
      assert join["portrait"].present?
      assert_equal [ 0.1, 0.2 ], join.values_at("x", "y")

      travel 1.second
      perform :move, x: 0.3, y: 0.4
      assert_equal %w[id p type x y], last_sent.keys.sort
      assert_equal "move", last_sent["type"]

      travel MapCursorsChannel::INTRODUCE_AFTER
      perform :move, x: 0.5, y: 0.5
      assert_equal "join", last_sent["type"], "a cursor quiet long enough for browsers to drop it is introduced again"
    end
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

  test "a newcomer is sent everyone already on the map, without themselves or anyone stale" do
    perform :move, x: 0.5, y: 0.5
    me = transmissions.find { |t| t["type"] == "you" }["id"]

    birch = create_veteran(name: "Birch", email: "birch@example.com", username: "birch")
    stub_connection current_user: birch
    subscribe
    roster = transmissions.reverse.find { |t| t["type"] == "roster" }
    assert_equal [ me ], roster["cursors"].map { |c| c["id"] }
    assert_equal "@ash", roster["cursors"].sole["name"]

    travel MapParty::Roster::FRESH + 1.second do
      stub_connection current_user: birch
      subscribe
      assert_empty transmissions.reverse.find { |t| t["type"] == "roster" }["cursors"]
    end
  end

  test "stepping away or leaving takes the cursor off the list and tells the room" do
    perform :move, x: 0.5, y: 0.5
    assert_equal 1, MapParty::Roster.all.size

    perform :away
    assert_equal "leave", last_sent["type"]
    assert_empty MapParty::Roster.all

    travel 1.second do
      perform :move, x: 0.4, y: 0.4
      assert_equal "join", last_sent["type"]
    end
    assert_broadcasts(MapCursorsChannel::STREAM, 1) { unsubscribe }
    assert_equal "leave", last_sent["type"]
    assert_empty MapParty::Roster.all
  end

  test "a reaction needs a real index and waits out its cooldown" do
    perform :move, x: 0.5, y: 0.5
    assert_no_broadcasts(MapCursorsChannel::STREAM) { perform :emote, index: 9, x: 0.5, y: 0.5 }
    freeze_time do
      assert_broadcasts(MapCursorsChannel::STREAM, 1) do
        perform :emote, index: 1, x: 0.5, y: 0.5
        perform :emote, index: 2, x: 0.5, y: 0.5
      end
    end
    assert_equal MapParty.emotes[1][:url], last_sent["emote"]
    assert_nil last_sent["portrait"]
  end

  test "a reaction from a subscription with no cursor on the map is dropped" do
    assert_no_broadcasts(MapCursorsChannel::STREAM) { perform :emote, index: 1, x: 0.5, y: 0.5 }

    perform :move, x: 0.5, y: 0.5
    perform :away
    assert_no_broadcasts(MapCursorsChannel::STREAM) { perform :emote, index: 1, x: 0.5, y: 0.5 }
  end

  test "extra subscriptions from one member share one cursor, one roster entry and one throttle" do
    first = subscription
    you = -> { transmissions.find { |t| t["type"] == "you" }["id"] }
    ids = [ you.call ]
    stub_connection current_user: @user
    subscribe({ "copy" => 1 })
    second = subscription
    ids << you.call
    assert_equal 1, ids.uniq.size

    freeze_time do
      assert_broadcasts(MapCursorsChannel::STREAM, 1) do
        first.perform_action("action" => "move", "x" => 0.1, "y" => 0.1)
        second.perform_action("action" => "move", "x" => 0.2, "y" => 0.2)
      end
      travel 0.2.seconds
      second.perform_action("action" => "move", "x" => 0.2, "y" => 0.2)
      first.perform_action("action" => "emote", "index" => 0, "x" => 0.1, "y" => 0.1)
      second.perform_action("action" => "emote", "index" => 0, "x" => 0.2, "y" => 0.2)
    end
    sent = broadcasts(MapCursorsChannel::STREAM).map { |b| JSON.parse(b) }
    assert_equal 1, sent.count { |b| b["type"] == "emote" }
    assert_equal ids.uniq, sent.map { |b| b["id"] }.uniq
    assert_equal 1, MapParty::Roster.all.size
  end
end
