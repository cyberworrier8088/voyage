# frozen_string_literal: true

class MapCursorsChannel < ApplicationCable::Channel
  STREAM = "map_cursors"
  TONES = %w[gold sky grape pink green red].freeze
  EMOTES = %w[👋 🎉 🔥 ❤️ 😂].freeze
  EMOTE_COOLDOWN = 1.5
  MOVE_EVERY = 0.025
  HELLO_EVERY = 3

  def subscribed
    @tag = SecureRandom.hex(4)
    stream_from STREAM
    transmit({ type: "you", id: @tag })
  end

  # Sent once the client has its confirmation, so the replies cannot outrun its stream.
  # Throttled: every hello makes the whole room re-send, so it must not be free to spam.
  def hello(_data = nil)
    return if @last_hello && Time.current - @last_hello < HELLO_EVERY

    @last_hello = Time.current
    broadcast(type: "join")
  end

  def unsubscribed
    broadcast(type: "leave")
  end

  # Positions are fractions of the map, never pixels, so every screen agrees where a cursor is.
  def move(data)
    x = data["x"].to_f
    y = data["y"].to_f
    return unless x.between?(0, 1) && y.between?(0, 1)
    return if @last_move && Time.current - @last_move < MOVE_EVERY

    @last_move = Time.current

    broadcast(type: "move", x: x.round(4), y: y.round(4),
              pointer: data["pointer"] == "touch" ? "touch" : "mouse")
  end

  # The cooldown is enforced here as well as in the browser, so a tampered client cannot flood the map.
  def emote(data)
    index = data["index"].to_i
    return unless index.between?(0, EMOTES.size - 1)
    return if @last_emote && Time.current - @last_emote < EMOTE_COOLDOWN

    x = data["x"].to_f.clamp(0, 1)
    y = data["y"].to_f.clamp(0, 1)
    @last_emote = Time.current
    broadcast(type: "emote", emote: EMOTES[index], x: x.round(4), y: y.round(4))
  end

  private

  def broadcast(payload)
    ActionCable.server.broadcast(STREAM, payload.merge(
      id: @tag, name: current_user.display_name, portrait: current_user.portrait_url,
      tone: TONES[current_user.id % TONES.size]
    ))
  end
end
