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
  CHAT_LIMIT = 60
  # Browsers hide a bubble this long after its last draft.
  CHAT_LINGER = 5
  # A bubble rewritten this many times is saved and the next draft starts a new row, so no version is dropped.
  CHAT_VERSIONS = 50
  DONE_EVERY = 1

  # Staff turning cursors off reaches every subscription through its own stream, so moves are
  # refused without reading the setting from the database each time.
  # A burst of subscriptions from one member (tabs restored together, or a script) reads and sends
  # the list once; the rest learn of each cursor from its next join.
  ROSTER_EVERY = 0.5

  # Every map drops every cursor when this goes off, and the list starts empty when it comes
  # back on, so each cursor is introduced again by its next move.
  def self.switch(enabled)
    MapParty::Roster.clear
    ActionCable.server.broadcast(SWITCH_STREAM, { type: enabled ? "on" : "off" })
  end

  # A bubble nobody ends (no Enter, no next draft, socket still open) would otherwise live only in
  # memory, and a deploy would drop it from the log.
  periodically :save_idle_bubble, every: CHAT_LINGER

  def subscribed
    # Actions and the periodic timer run on the cable worker pool, so two can touch @bubble at once.
    @chat_lock = Monitor.new
    @tag = MapParty.cursor_id(current_user)
    @owner = SecureRandom.hex(8)
    @off = !Setting.current.map_cursors_enabled
    stream_from STREAM
    stream_from SWITCH_STREAM, ->(json) { switched(ActiveSupport::JSON.decode(json)) }
    transmit({ type: "you", id: @tag })
    transmit({ type: "off" }) if @off
    send_roster = !@off && MapParty::Roster.claim("roster:#{@tag}", ROSTER_EVERY)
    transmit({ type: "roster", cursors: send_roster ? MapParty::Roster.all(except: @tag) : [] })
  end

  def unsubscribed
    save_bubble
    step_away
  end

  def away(_data = nil)
    save_bubble if MapParty::Roster.claim("done:#{@tag}", DONE_EVERY)
    step_away
  end

  # Positions are fractions of the map, never pixels, so every screen agrees where a cursor is.
  def move(data)
    return if @off

    x = fraction(data["x"])
    y = fraction(data["y"])
    # Without a username display_name falls back to the member's full legal name.
    return unless x && y && current_user.username.present?
    return unless MapParty::Roster.claim("move:#{@tag}", MOVE_EVERY)

    @cursor = identity.merge(x: x.round(4), y: y.round(4), p: data["pointer"] == "touch" ? "touch" : "mouse")
    place
  end

  # The cooldown is enforced here as well as in the browser, so a tampered client cannot flood the map.
  # Only a subscription that has placed a cursor can react, so every reaction is shown under a name.
  def emote(data)
    index = Integer(data["index"], exception: false)
    emotes = MapParty.emotes
    return unless @cursor && !@off && index&.between?(0, emotes.size - 1)
    return unless MapParty::Roster.claim("emote:#{@tag}", EMOTE_COOLDOWN)

    place unless @joined
    x = fraction(data["x"]) || 0.5
    y = fraction(data["y"]) || 0.5
    broadcast(type: "emote", id: @tag, emote: emotes[index][:url], label: emotes[index][:name],
              x: x.round(4), y: y.round(4))
  end

  # Drafts are broadcast as typed and kept in memory; the bubble is written once, when it ends.
  def draft(data)
    text = data["text"]
    return unless @cursor && !@off && text.is_a?(String) && text.valid_encoding? && !text.include?("\0")

    text = StyledText.plain(text).squish
    return if text.length > CHAT_LIMIT
    return unless MapParty::Roster.claim("draft:#{@tag}", MOVE_EVERY)

    @chat_lock.synchronize do
      save_bubble if @bubble && (Time.current - @bubble[:at] > CHAT_LINGER || @bubble[:shown].size >= CHAT_VERSIONS)
      @bubble ||= { body: "", shown: [], started_at: Time.current }
      @bubble[:shown] << @bubble[:body] if @bubble[:body].present? && !text.start_with?(@bubble[:body])
      @bubble[:body] = text
      @bubble[:at] = Time.current
      @bubble[:cleared] = false
    end

    place unless @joined
    broadcast(text.empty? ? { type: "clear", id: @tag } : { type: "draft", id: @tag, text: text })
  end

  # Enter sends keep, leaving the last text on screens until it fades; Esc clears it now.
  def done(data)
    return unless @bubble

    clear = data["keep"] != true &&
            @chat_lock.synchronize { @bubble && !@bubble[:cleared] && (@bubble[:cleared] = true) }

    # Alternating draft and done would otherwise write a row per draft; a bubble that isn't saved
    # here stays open and is saved when it next ends.
    save_bubble if MapParty::Roster.claim("done:#{@tag}", DONE_EVERY)
    broadcast(type: "clear", id: @tag) if clear
  end

  private

  def step_away
    return unless @joined

    @joined = false
    return unless MapParty::Roster.remove(@tag, owner: @owner)

    MapParty::Moves.discard(@tag)
    broadcast(type: "leave", id: @tag)
  end

  # A channel exception reaches Sentry once per payload, so a database error is logged instead of
  # raised on every keystroke.
  def save_idle_bubble
    @chat_lock.synchronize { save_bubble if @bubble && Time.current - @bubble[:at] > CHAT_LINGER }
  end

  def save_bubble
    bubble = @chat_lock.synchronize do
      taken = @bubble
      @bubble = nil
      taken
    end
    return unless bubble && (bubble[:body].present? || bubble[:shown].any?)

    MapChatMessage.create!(user: current_user, body: bubble[:body], shown: bubble[:shown], started_at: bubble[:started_at],
                           ended_at: [ bubble[:at] + CHAT_LINGER, Time.current ].min)
  rescue ActiveRecord::ActiveRecordError => e
    Rails.logger.warn("[map chat] couldn't save a message from user #{current_user.id}: #{e.message}")
  end

  # A cursor missing from the list (first move, stepped away, taken off by another tab or by staff)
  # is sent with who it is; one already there goes out with the next batch of positions.
  def place
    added = MapParty::Roster.put(@tag, @cursor, owner: @owner)
    introduce = added || !@joined || Time.current - @introduced_at >= INTRODUCE_AFTER
    @joined = true
    return MapParty::Moves.add(@cursor.slice(:id, :x, :y, :p)) unless introduce

    @introduced_at = Time.current
    broadcast(@cursor.merge(type: "join"))
  end

  def switched(message)
    @off = message["type"] == "off"
    save_bubble if @off
    @joined = false
    @cursor = nil if @off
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
