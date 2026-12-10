# frozen_string_literal: true

require "test_helper"

# Ways the cursor list could go wrong: a newcomer missing someone already on the map or seeing
# themselves, a cursor that left (or went quiet) still being handed out, identity resent with every
# move, a tampered client flooding the room faster than the throttle, one member opening many
# subscriptions to get many cursors or a throttle each, or a reaction sent with no cursor to name it.
class MapCursorsChannelTest < ActionCable::Channel::TestCase
  setup do
    MapParty::Roster.clear
    MapParty::Moves.interval = nil
    @user = create_veteran(name: "Ash", email: "ash@example.com", username: "ash")
    stub_connection current_user: @user
    subscribe
  end

  teardown do
    MapParty::Roster.clear
    MapParty::Moves.reset!
  end

  def last_sent = JSON.parse(broadcasts(MapCursorsChannel::STREAM).last)

  def type_out(*texts)
    texts.each do |text|
      travel 1.second
      perform :draft, text: text
    end
  end

  # Ways chat could go wrong: text other members saw missing from the log (deleted before Enter,
  # left idle, socket closed), a row written per keystroke, oversized or junk text broadcast or
  # raising, a member with no cursor (or with staff switched off) chatting under no name.
  test "each draft reaches the room under the cursor id, squished, and nothing is written while typing" do
    freeze_time
    perform :move, x: 0.5, y: 0.5
    me = transmissions.find { |t| t["type"] == "you" }["id"]

    type_out("  hi   there ")
    assert_equal({ "type" => "draft", "id" => me, "text" => "hi there" }, last_sent)
    assert_no_broadcasts(MapCursorsChannel::STREAM) { perform :draft, text: "hi there!" }

    travel 1.second
    assert_no_broadcasts(MapCursorsChannel::STREAM) { perform :draft, text: "a" * 61 }
    assert_broadcasts(MapCursorsChannel::STREAM, 1) { perform :draft, text: "😀" * 60 }
    assert_empty MapChatMessage.all
  end

  test "styled letters reach the room and the log as plain letters" do
    freeze_time
    perform :move, x: 0.5, y: 0.5

    type_out("𝓯𝓻𝓮𝓮 ｃｏｉｎｓ")
    assert_equal "free coins", last_sent["text"]
    perform :done, keep: true
    assert_equal "free coins", MapChatMessage.sole.body
  end

  test "a bubble that only grew is saved once with nothing in shown, and Enter leaves it on screen" do
    freeze_time
    perform :move, x: 0.5, y: 0.5
    type_out("hel", "hello")

    assert_no_broadcasts(MapCursorsChannel::STREAM) { perform :done, keep: true }
    row = MapChatMessage.sole
    assert_equal [ @user, "hello", [] ], [ row.user, row.body, row.shown ]
    assert_no_difference(-> { MapChatMessage.count }) { perform :done, keep: true }
  end

  test "text shortened or replaced before sending is kept in shown, and Esc clears the bubble" do
    freeze_time
    perform :move, x: 0.5, y: 0.5
    type_out("hello", "he", "hey")

    perform :done
    assert_equal "clear", last_sent["type"]
    row = MapChatMessage.sole
    assert_equal [ "hey", [ "hello" ] ], [ row.body, row.shown ]
  end

  test "deleting every letter clears the bubble but keeps the same row" do
    freeze_time
    perform :move, x: 0.5, y: 0.5
    type_out("hi", "")
    assert_equal "clear", last_sent["type"]
    type_out("yo")
    perform :done, keep: true

    type_out("oops", "")
    perform :done

    assert_equal [ [ "yo", [ "hi" ] ], [ "", [ "oops" ] ] ],
                 MapChatMessage.order(:started_at).map { |m| [ m.body, m.shown ] }
  end

  test "a bubble left idle is saved by the next draft, ending when it disappeared from screens" do
    freeze_time
    perform :move, x: 0.5, y: 0.5
    type_out("first")
    last_draft = Time.current
    travel 6.seconds
    type_out("second")

    row = MapChatMessage.sole
    assert_equal "first", row.body
    assert_equal last_draft + 5.seconds, row.ended_at
    perform :done
    assert_equal %w[first second], MapChatMessage.order(:started_at).pluck(:body)
  end

  test "a bubble nobody ends is saved by the idle check, not held until the socket closes" do
    freeze_time
    perform :move, x: 0.5, y: 0.5
    type_out("still here")
    subscription.send(:save_idle_bubble)
    assert_empty MapChatMessage.all

    travel 6.seconds
    subscription.send(:save_idle_bubble)
    assert_equal "still here", MapChatMessage.sole.body
  end

  test "a pending bubble is saved when the member steps away or the socket closes" do
    freeze_time
    perform :move, x: 0.5, y: 0.5
    type_out("brb")
    perform :away
    type_out("bye")
    unsubscribe

    assert_equal %w[brb bye], MapChatMessage.order(:started_at).pluck(:body)
  end

  test "a client alternating draft and done writes at most one row a second and loses no text" do
    freeze_time
    perform :move, x: 0.5, y: 0.5
    10.times do |i|
      travel_to Time.current + 0.1.seconds, with_usec: true
      perform :draft, text: "spam #{i}"
      perform :done, keep: true
    end
    travel 1.second
    perform :done, keep: true

    rows = MapChatMessage.order(:started_at)
    assert_equal 2, rows.size
    assert_equal (0..9).map { |i| "spam #{i}" }, rows.flat_map { |m| m.shown + [ m.body ] }
  end

  test "a client alternating draft and away writes at most one row a second and loses no text" do
    freeze_time
    perform :move, x: 0.5, y: 0.5
    10.times do |i|
      travel_to Time.current + 0.1.seconds, with_usec: true
      perform :draft, text: "spam #{i}"
      perform :away
    end
    assert_operator MapChatMessage.count, :<=, 1

    unsubscribe
    assert_equal (0..9).map { |i| "spam #{i}" }, MapChatMessage.order(:started_at).flat_map { |m| m.shown + [ m.body ] }
  end

  test "repeated Esc without a new draft clears the bubble once, even while saving waits" do
    freeze_time
    perform :move, x: 0.5, y: 0.5
    type_out("hi")
    perform :done
    travel_to Time.current + 0.1.seconds, with_usec: true
    perform :draft, text: "again"

    assert_broadcasts(MapCursorsChannel::STREAM, 1) { 20.times { perform :done } }
  end

  test "a member rewriting one bubble many times has every version kept across rows" do
    freeze_time
    perform :move, x: 0.5, y: 0.5
    versions = 120.times.map { |i| "line #{i}." }
    type_out(*versions)
    perform :done

    logged = MapChatMessage.order(:started_at).flat_map { |m| m.shown + [ m.body ] }
    assert_equal versions, logged
  end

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
      assert_equal "moves", last_sent["type"]
      assert_equal %w[id p x y], last_sent["cursors"].sole.keys.sort

      travel MapCursorsChannel::INTRODUCE_AFTER
      perform :move, x: 0.5, y: 0.5
      assert_equal "join", last_sent["type"], "a cursor quiet long enough for browsers to drop it is introduced again"
    end
  end

  test "moves within one tick reach the room as one message, keeping each cursor's latest position" do
    MapParty::Moves.interval = 60
    birch = create_veteran(name: "Birch", email: "birch@example.com", username: "birch")
    ash_sub = subscription
    stub_connection current_user: birch
    subscribe
    birch_sub = subscription

    freeze_time
    [ ash_sub, birch_sub ].each { |s| s.perform_action("action" => "move", "x" => 0.1, "y" => 0.1) }
    travel 1.second
    assert_no_broadcasts(MapCursorsChannel::STREAM) do
      ash_sub.perform_action("action" => "move", "x" => 0.2, "y" => 0.2)
      birch_sub.perform_action("action" => "move", "x" => 0.3, "y" => 0.3)
    end
    travel 1.second
    ash_sub.perform_action("action" => "move", "x" => 0.4, "y" => 0.4)

    assert_broadcasts(MapCursorsChannel::STREAM, 1) { MapParty::Moves.flush }
    assert_equal [ [ 0.3, 0.3 ], [ 0.4, 0.4 ] ], last_sent["cursors"].map { |c| c.values_at("x", "y") }.sort

    travel 1.second
    ash_sub.perform_action("action" => "move", "x" => 0.5, "y" => 0.5)
    ash_sub.perform_action("action" => "away")
    assert_no_broadcasts(MapCursorsChannel::STREAM) { MapParty::Moves.flush }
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
    freeze_time
    perform :move, x: 0.5, y: 0.5
    assert_equal 1, MapParty::Roster.all.size

    perform :away
    assert_equal "leave", last_sent["type"]
    assert_empty MapParty::Roster.all

    travel 1.second
    perform :move, x: 0.4, y: 0.4
    assert_equal "join", last_sent["type"]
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

  test "values of the wrong type are dropped without raising" do
    junk = [ [ 1 ], { "a" => 1 }, "NaN", "Infinity", nil, true ]
    assert_no_broadcasts(MapCursorsChannel::STREAM) do
      junk.each do |value|
        perform :move, x: value, y: 0.5
        perform :move, x: 0.5, y: value
      end
    end

    perform :move, x: 0.5, y: 0.5
    travel 1.second do
      assert_no_broadcasts(MapCursorsChannel::STREAM) do
        junk.each { |value| perform :emote, index: value, x: 0.5, y: 0.5 }
      end
      assert_broadcasts(MapCursorsChannel::STREAM, 1) { perform :emote, index: 0, x: [ 1 ], y: {} }
    end

    travel 2.seconds do
      assert_no_broadcasts(MapCursorsChannel::STREAM) do
        [ [ "hi" ], { "a" => "hi" }, nil, true, 5, "a\u0000b", "\xFF".dup.force_encoding(Encoding::UTF_8) ].each do |value|
          perform :draft, text: value
          perform :done, keep: value
        end
      end
    end
    assert_empty MapChatMessage.all

    [ [ "move" ], "move", 1, { "action" => [ 1 ] }, { "action" => 5 }, { "action" => true } ].each do |data|
      subscription.perform_action(data)
    end
  end

  test "a member without a username can watch but never shows a cursor, so their full name is never sent" do
    nameless = create_veteran(name: "Ada Lovelace", email: "ada@example.com", username: "ada")
    nameless.update_column(:username, nil)
    stub_connection current_user: nameless
    subscribe
    assert transmissions.any? { |t| t["type"] == "roster" }

    assert_no_broadcasts(MapCursorsChannel::STREAM) do
      perform :move, x: 0.5, y: 0.5
      perform :emote, index: 0, x: 0.5, y: 0.5
    end
    assert_empty MapParty::Roster.all
  end

  test "the subscribe and unsubscribe callbacks can't be called as actions" do
    perform :move, x: 0.5, y: 0.5
    rosters = transmissions.count { |t| t["type"] == "roster" }

    assert_no_broadcasts(MapCursorsChannel::STREAM) do
      3.times { perform :subscribed }
      perform :unsubscribed
    end
    assert_equal rosters, transmissions.count { |t| t["type"] == "roster" }
    assert_equal [ MapCursorsChannel::STREAM, MapCursorsChannel::SWITCH_STREAM ], subscription.streams
    assert_empty MapCursorsChannel.action_methods & %w[subscribed unsubscribed]
    assert_empty MapWeatherChannel.action_methods & %w[subscribed unsubscribed]
  end

  test "while staff have cursors switched off, a newcomer is told so and can't place a cursor or react" do
    perform :move, x: 0.5, y: 0.5
    Setting.current.update!(map_cursors_enabled: false)
    assert_empty MapParty::Roster.all

    birch = create_veteran(name: "Birch", email: "birch@example.com", username: "birch")
    stub_connection current_user: birch
    subscribe
    assert_includes transmissions, { "type" => "off" }
    assert_empty transmissions.find { |t| t["type"] == "roster" }["cursors"]

    assert_no_broadcasts(MapCursorsChannel::STREAM) do
      perform :move, x: 0.5, y: 0.5
      perform :emote, index: 0, x: 0.5, y: 0.5
      perform :draft, text: "hi"
      perform :done
    end
    assert_empty MapChatMessage.all
  end

  test "an old subscription leaving doesn't take away the cursor a newer one of the same member placed" do
    freeze_time
    old = subscription
    old.perform_action("action" => "move", "x" => 0.1, "y" => 0.1)
    stub_connection current_user: @user
    subscribe({ "tab" => 2 })
    travel 1.second
    perform :move, x: 0.2, y: 0.2

    assert_no_broadcasts(MapCursorsChannel::STREAM) { old.unsubscribe_from_channel }
    assert_equal [ [ 0.2, 0.2 ] ], MapParty::Roster.all.map { |c| c.values_at("x", "y") }
    assert_not MapParty::Roster.all.sole.key?("owner")
  end

  test "a cursor taken off the map is introduced again by whichever subscription moves next" do
    freeze_time
    first = subscription
    first.perform_action("action" => "move", "x" => 0.1, "y" => 0.1)
    stub_connection current_user: @user
    subscribe({ "tab" => 2 })
    travel 1.second
    perform :move, x: 0.2, y: 0.2
    perform :away
    assert_equal "leave", last_sent["type"]

    travel 1.second
    first.perform_action("action" => "move", "x" => 0.3, "y" => 0.3)
    assert_equal "join", last_sent["type"]
    assert_equal "@ash", last_sent["name"]
  end

  test "a reaction after stepping away puts the cursor back first, so it's still shown under a name" do
    freeze_time
    perform :move, x: 0.4, y: 0.4
    perform :away
    travel 1.second

    perform :emote, index: 0, x: 0.4, y: 0.4
    sent = broadcasts(MapCursorsChannel::STREAM).last(2).map { |b| JSON.parse(b) }
    assert_equal %w[join emote], sent.map { |b| b["type"] }
  end

  test "a burst of subscriptions from one member gets the cursor list once, not once each" do
    perform :move, x: 0.5, y: 0.5
    birch = create_veteran(name: "Birch", email: "birch@example.com", username: "birch")
    freeze_time
    rosters = 3.times.map do |i|
      stub_connection current_user: birch
      subscribe({ "tab" => i })
      transmissions.find { |t| t["type"] == "roster" }["cursors"].size
    end
    assert_equal [ 1, 0, 0 ], rosters
  end

  test "switching cursors back on starts from an empty list" do
    perform :move, x: 0.5, y: 0.5
    MapCursorsChannel.switch(true)
    assert_empty MapParty::Roster.all
  end

  test "a reaction or chat from a subscription that never placed a cursor is dropped" do
    assert_no_broadcasts(MapCursorsChannel::STREAM) do
      perform :emote, index: 1, x: 0.5, y: 0.5
      perform :draft, text: "hi"
      perform :done
    end
    assert_empty MapChatMessage.all
  end

  test "a draft after stepping away puts the cursor back first, so it's still shown under a name" do
    freeze_time
    perform :move, x: 0.4, y: 0.4
    perform :away
    type_out("back")
    sent = broadcasts(MapCursorsChannel::STREAM).last(2).map { |b| JSON.parse(b) }
    assert_equal %w[join draft], sent.map { |b| b["type"] }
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
