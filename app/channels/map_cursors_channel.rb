# frozen_string_literal: true

# Every message here goes to everyone on the map, so moves carry only an id and a position;
# who the id belongs to is sent once, in the join.
class MapCursorsChannel < ApplicationCable::Channel
  STREAM = "map_cursors"
  EMOTE_COOLDOWN = 0.5
  # Matches the browser's 100ms send interval, less some slack for network jitter.
  MOVE_EVERY = 0.09
  # Browsers drop a cursor quiet for 30s, and a newcomer's roster can miss a join sent while its
  # stream was still attaching, so identity is re-sent every 20s whether the cursor paused or not.
  INTRODUCE_AFTER = 20
  SWITCH_STREAM = "map_cursors:switch"

  # Staff turning cursors off reaches every subscription through its own stream, so moves are
  # refused without reading the setting from the database each time.
  def self.switch(enabled)
    MapParty::Roster.clear unless enabled
    ActionCable.server.broadcast(SWITCH_STREAM, { type: enabled ? "on" : "off" })
  end

  def subscribed
    @tag = MapParty.cursor_id(current_user)
    @off = !Setting.current.map_cursors_enabled
    stream_from STREAM
    stream_from SWITCH_STREAM, ->(json) { switched(ActiveSupport::JSON.decode(json)) }
    transmit({ type: "you", id: @tag })
    transmit({ type: "off" }) if @off
    transmit({ type: "roster", cursors: @off ? [] : MapParty::Roster.all(except: @tag) })
  end

  def unsubscribed
    away
  end

  def away(_data = nil)
    return unless @joined

    @joined = false
    MapParty::Roster.remove(@tag)
    MapParty::Moves.discard(@tag)
    broadcast(type: "leave", id: @tag)
  end

  # Positions are fractions of the map, never pixels, so every screen agrees where a cursor is.
  def move(data)
    return if @off

    x = fraction(data["x"])
    y = fraction(data["y"])
    # Without a username display_name falls back to the member's full legal name.
    return unless x && y && current_user.username.present?
    return unless MapParty::Roster.claim("move:#{@tag}", MOVE_EVERY)

    known = @joined && Time.current - @introduced_at < INTRODUCE_AFTER
    @joined = true
    @introduced_at = Time.current unless known
    cursor = identity.merge(x: x.round(4), y: y.round(4), p: data["pointer"] == "touch" ? "touch" : "mouse")
    MapParty::Roster.put(@tag, cursor)
    known ? MapParty::Moves.add(cursor.slice(:id, :x, :y, :p)) : broadcast(cursor.merge(type: "join"))
  end

  # The cooldown is enforced here as well as in the browser, so a tampered client cannot flood the map.
  # Only a cursor on the map can react, so every reaction is shown under a name.
  def emote(data)
    index = Integer(data["index"], exception: false)
    emotes = MapParty.emotes
    return unless @joined && !@off && index&.between?(0, emotes.size - 1)
    return unless MapParty::Roster.claim("emote:#{@tag}", EMOTE_COOLDOWN)

    x = fraction(data["x"]) || 0.5
    y = fraction(data["y"]) || 0.5
    broadcast(type: "emote", id: @tag, emote: emotes[index][:url], label: emotes[index][:name],
              x: x.round(4), y: y.round(4))
  end

  private

  # Every map dropped every cursor when this went off, so the next move after it comes back on
  # must introduce the cursor again.
  def switched(message)
    @off = message["type"] == "off"
    @joined = false if @off
    transmit(message)
  end

  # Anything a client sends that isn't a number from 0 to 1 is nil, never an exception: Sentry
  # reports every exception raised in a channel, so a junk payload must not cost an event.
  def fraction(value)
    number = Float(value, exception: false)
    number if number&.between?(0, 1)
  end

  def identity
    @identity ||= { id: @tag, name: current_user.display_name, portrait: current_user.portrait_url,
                    tone: MapParty.tone_for(current_user) }
  end

  def broadcast(payload) = ActionCable.server.broadcast(STREAM, payload)
end
