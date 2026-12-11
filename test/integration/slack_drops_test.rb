# frozen_string_literal: true

require "test_helper"

class SlackDropsTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  CHANNEL = "CVOYAGE"
  SECRET = "signing-secret"
  ARTIFACTS = Rails.root.join("tmp/slack_drops")

  setup do
    Rails.application.config.slack.token = "xoxb-test"
    Rails.application.config.slack.signing_secret = SECRET
    Rails.application.config.slack.drops_channel_id = CHANNEL
    @posted = []
    stub_request(:post, slack_url("chat.postMessage")).to_return do |request|
      @posted << JSON.parse(request.body)
      slack_ok(ts: "1700000100.000#{@posted.size}")
    end
    @ephemerals = []
    stub_request(:post, slack_url("chat.postEphemeral")).to_return do |request|
      @ephemerals << JSON.parse(request.body)
      slack_ok
    end
    @updates = []
    stub_request(:post, slack_url("chat.update")).to_return do |request|
      @updates << JSON.parse(request.body)
      slack_ok
    end
  end

  teardown do
    Rails.application.config.slack.token = nil
    Rails.application.config.slack.signing_secret = nil
    Rails.application.config.slack.drops_channel_id = nil
  end

  test "answers Slack's url verification challenge" do
    post_event({ type: "url_verification", challenge: "abc123" }, wrap: false)

    assert_response :success
    assert_equal "abc123", response.body
  end

  test "refuses a request with a bad signature" do
    post "/webhooks/slack/events", params: { type: "url_verification", challenge: "x" }.to_json,
                                   headers: { "Content-Type" => "application/json",
                                              "X-Slack-Request-Timestamp" => Time.current.to_i.to_s,
                                              "X-Slack-Signature" => "v0=nope" }

    assert_response :unauthorized
  end

  test "refuses a correctly signed request older than five minutes" do
    post_event({ type: "url_verification", challenge: "x" }, wrap: false, at: 6.minutes.ago)

    assert_response :unauthorized
  end

  test "tracks huddle participants from the huddle thread message and its edits" do
    start_huddle(participants: %w[UALICE], started: 10.minutes.ago)
    huddle = SlackHuddle.find_by!(room_id: "R1")

    assert_equal "1700000000.000100", huddle.thread_ts
    assert huddle.present_for?("UALICE", 5.minutes)
    assert_not_nil huddle.next_drop_at

    update_huddle(participants: %w[UALICE UBOB])
    assert huddle.reload.participants.key?("UBOB")
    assert_not huddle.present_for?("UBOB", 5.minutes)

    update_huddle(participants: %w[UBOB])
    assert_not huddle.reload.participants.key?("UALICE")

    update_huddle(participants: [], has_ended: true)
    assert huddle.reload.ended?
  end

  test "a due huddle drop posts a claim button in the huddle thread" do
    create_user(slack_id: "UALICE")
    create_user(slack_id: "UBOB")
    start_huddle(participants: %w[UALICE UBOB], started: 20.minutes.ago)
    huddle = SlackHuddle.find_by!(room_id: "R1")
    huddle.update!(next_drop_at: 1.minute.ago)
    stub_huddle_history(participants: %w[UALICE UBOB])

    perform_enqueued_jobs { SlackHuddleDropJob.perform_now(huddle.id) }

    drop = SlackDrop.huddle.last
    assert_equal huddle, drop.slack_huddle
    post = @posted.last
    assert_equal CHANNEL, post["channel"]
    assert_equal huddle.thread_ts, post["thread_ts"]
    button = post["blocks"].flat_map { |block| block["elements"].to_a }.find { |e| e["type"] == "button" }
    assert_equal drop.id.to_s, button["value"]
    assert_operator huddle.reload.next_drop_at, :>, Time.current
    save_artifact("huddle_drop_message", post)
  end

  test "a huddle with one person settled in gets no drop, but the next one is still scheduled" do
    start_huddle(participants: %w[UALICE], started: 20.minutes.ago)
    huddle = SlackHuddle.find_by!(room_id: "R1")
    update_huddle(participants: %w[UALICE UBOB])
    huddle.update!(next_drop_at: 1.minute.ago)
    stub_huddle_history(participants: %w[UALICE UBOB])

    perform_enqueued_jobs { SlackHuddleDropJob.perform_now(huddle.id) }

    assert_empty SlackDrop.all
    assert_empty @posted
    assert_operator huddle.reload.next_drop_at, :>, Time.current
  end

  test "a huddle with one verified member and a Slack account without one gets no drop" do
    create_user(slack_id: "UALICE")
    start_huddle(participants: %w[UALICE UALT], started: 20.minutes.ago)
    huddle = SlackHuddle.find_by!(room_id: "R1")
    huddle.update!(next_drop_at: 1.minute.ago)
    stub_huddle_history(participants: %w[UALICE UALT])

    perform_enqueued_jobs { SlackHuddleDropJob.perform_now(huddle.id) }

    assert_empty SlackDrop.all
    assert_empty @posted
  end

  test "a huddle drop is not posted once the huddle has ended" do
    start_huddle(participants: %w[UALICE], started: 20.minutes.ago)
    huddle = SlackHuddle.find_by!(room_id: "R1")
    huddle.update!(next_drop_at: 1.minute.ago)
    stub_huddle_history(participants: [], has_ended: true)

    perform_enqueued_jobs { SlackHuddleDropJob.perform_now(huddle.id) }

    assert_empty SlackDrop.all
    assert huddle.reload.ended?
  end

  test "someone in the huddle for over five minutes claims the drop and Cecil congratulates them" do
    alice = create_user(slack_id: "UALICE")
    drop = huddle_drop(participants: { "UALICE" => 10.minutes.ago })

    perform_enqueued_jobs { claim(drop, "UALICE") }

    assert_response :success
    assert_equal alice, drop.reload.claimed_by
    assert_equal 2, alice.ledger_entries.slack_drop.sum(:coins)
    congrats = @posted.last
    assert_equal drop.thread_ts, congrats["thread_ts"]
    assert_includes congrats["text"], "<@UALICE>"
    assert_equal drop.message_ts, @updates.last["ts"]
    assert_empty @ephemerals
    save_artifact("huddle_drop_claimed", { congratulation: congrats, updated_drop: @updates.last })
  end

  test "only the first claim pays" do
    alice = create_user(slack_id: "UALICE")
    bob = create_user(slack_id: "UBOB")
    drop = huddle_drop(participants: { "UALICE" => 10.minutes.ago, "UBOB" => 10.minutes.ago })

    perform_enqueued_jobs do
      claim(drop, "UALICE")
      claim(drop, "UBOB")
    end

    assert_equal 2, alice.ledger_entries.slack_drop.sum(:coins)
    assert_equal 0, bob.ledger_entries.slack_drop.count
    assert_match(/already/i, @ephemerals.last["text"])
    assert_equal "UBOB", @ephemerals.last["user"]
  end

  test "refuses someone who joined the huddle under five minutes ago" do
    create_user(slack_id: "UALICE")
    drop = huddle_drop(participants: { "UALICE" => 2.minutes.ago })

    perform_enqueued_jobs { claim(drop, "UALICE") }

    assert_nil drop.reload.claimed_at
    assert_equal "UALICE", @ephemerals.last["user"]
    assert_equal drop.thread_ts, @ephemerals.last["thread_ts"]
    assert_includes @ephemerals.last["text"], "more than five minutes"
  end

  test "refuses someone who isn't in the huddle at all" do
    create_user(slack_id: "UALICE")
    drop = huddle_drop(participants: { "UBOB" => 10.minutes.ago })

    perform_enqueued_jobs { claim(drop, "UALICE") }

    assert_nil drop.reload.claimed_at
    assert_includes @ephemerals.last["text"], "more than five minutes"
  end

  test "refuses someone with no Voyage account" do
    drop = huddle_drop(participants: { "USTRANGER" => 10.minutes.ago })

    perform_enqueued_jobs { claim(drop, "USTRANGER") }

    assert_nil drop.reload.claimed_at
    assert_includes @ephemerals.last["text"], "don't have an account"
  end

  test "refuses someone whose identity isn't verified" do
    create_user(slack_id: "UALICE", ysws_eligible: false, verification_status: "pending")
    drop = huddle_drop(participants: { "UALICE" => 10.minutes.ago })

    perform_enqueued_jobs { claim(drop, "UALICE") }

    assert_nil drop.reload.claimed_at
    assert_equal "UALICE", @ephemerals.last["user"]
    assert_match(/verif/i, @ephemerals.last["text"])
    save_artifact("unverified_refusal", @ephemerals.last)
  end

  test "refuses a claim that would take someone past the drop limit for the last 7 days" do
    assert_equal 6, SlackDrop::COIN_LIMIT
    alice = create_user(slack_id: "UALICE")
    old = message_drop("1700000060.000001")
    LedgerEntry.grant!(user: alice, kind: :slack_drop, source: old, coins: SlackDrop::COIN_LIMIT)
    alice.ledger_entries.slack_drop.update_all(created_at: 8.days.ago)

    first = message_drop("1700000070.000001")
    perform_enqueued_jobs { claim(first, "UALICE") }
    assert_equal alice, first.reload.claimed_by

    topped_up = message_drop("1700000080.000001")
    LedgerEntry.grant!(user: alice, kind: :slack_drop, source: topped_up,
                       coins: SlackDrop::COIN_LIMIT - first.coins - 1)
    second = message_drop("1700000090.000001")
    perform_enqueued_jobs { claim(second, "UALICE") }

    assert_nil second.reload.claimed_at
    assert_equal SlackDrop::COIN_LIMIT - 1, alice.ledger_entries.slack_drop.where(created_at: 7.days.ago..).sum(:coins)
    assert_equal "UALICE", @ephemerals.last["user"]
    assert_includes @ephemerals.last["text"], "#{SlackDrop::COIN_LIMIT} coins"
    assert_includes @ephemerals.last["text"], "7 days"
    save_artifact("drop_limit_refusal", @ephemerals.last)
  end

  test "refuses someone who has aged out" do
    create_user(slack_id: "UALICE", aged_out: true)
    drop = huddle_drop(participants: { "UALICE" => 10.minutes.ago })

    perform_enqueued_jobs { claim(drop, "UALICE") }

    assert_nil drop.reload.claimed_at
    assert_match(/over 18/i, @ephemerals.last["text"])
  end

  test "refuses someone banned on Hackatime" do
    alice = create_user(slack_id: "UALICE", hackatime_trust_level: "red")
    drop = huddle_drop(participants: { "UALICE" => 10.minutes.ago })

    perform_enqueued_jobs { claim(drop, "UALICE") }

    assert_nil drop.reload.claimed_at
    assert_includes @ephemerals.last["text"], "banned on Hackatime"

    sign_in_as(create_user(admin: true))
    get "/admin/users/#{alice.id}"
    assert_includes response.body, "Can't collect Slack drops while banned on Hackatime."
    save_artifact("admin_user_drops_hackatime_banned", response.body, ext: "html")
  end

  test "an admin disables and re-enables someone's drops from their user page" do
    admin = create_user(admin: true)
    alice = create_user(slack_id: "UALICE")
    sign_in_as(admin)

    post "/admin/users/#{alice.id}/disable_drops"
    assert_redirected_to "/admin/users/#{alice.id}"
    assert alice.reload.slack_drops_disabled?
    follow_redirect!
    assert_includes response.body, "Enable Slack drops"
    save_artifact("admin_user_drops_disabled", response.body, ext: "html")

    drop = huddle_drop(participants: { "UALICE" => 10.minutes.ago })
    perform_enqueued_jobs { claim(drop, "UALICE") }
    assert_nil drop.reload.claimed_at
    assert_includes @ephemerals.last["text"], "An admin has disabled your ability to collect drops"

    post "/admin/users/#{alice.id}/enable_drops"
    assert_not alice.reload.slack_drops_disabled?
    assert_equal 2, AdminAction.where(target: alice, action: %w[user.drops_disabled user.drops_enabled]).count
  end

  test "a participant can't disable drops" do
    alice = create_user(slack_id: "UALICE")
    sign_in_as(create_user)

    post "/admin/users/#{alice.id}/disable_drops"

    assert_not alice.reload.slack_drops_disabled?
  end

  test "every few hundred channel messages drops coins anyone verified can claim" do
    Setting.current.update_columns(slack_messages_until_drop: 3)
    bob = create_user(slack_id: "UBOB")

    perform_enqueued_jobs do
      2.times { |i| post_event(message_event(user: "UBOB", ts: "1700000200.00000#{i}")) }
      post_event(message_event(user: "UBOT", ts: "1700000200.000009", bot_id: "B1"))
      post_event(message_event(user: "UBOB", ts: "1700000200.000010", channel: "COTHER"))
      assert_empty SlackDrop.all

      post_event(message_event(user: "UBOB", ts: "1700000200.000011"))
    end

    drop = SlackDrop.messages.sole
    assert_nil drop.thread_ts
    assert_nil @posted.last["thread_ts"]
    assert_predicate drop.message_ts, :present?
    assert_equal 0, Setting.current.slack_messages_since_drop
    assert_includes 250..350, Setting.current.slack_messages_until_drop
    save_artifact("message_drop_message", @posted.last)

    perform_enqueued_jobs { claim(drop, "UBOB") }

    assert_equal bob, drop.reload.claimed_by
    assert_equal drop.message_ts, @posted.last["thread_ts"]
  end

  test "after the program ends, no drops are made and an open drop can't be claimed" do
    create_user(slack_id: "UBOB")
    open_drop = message_drop("1700000500.000001")
    Setting.current.update!(program_ends_on: Date.yesterday)
    Setting.current.update_columns(slack_messages_until_drop: 1)

    perform_enqueued_jobs do
      post_event(message_event(user: "UBOB", ts: "1700000500.000002"))
      claim(open_drop, "UBOB")
    end

    assert_equal [ open_drop ], SlackDrop.all.to_a
    assert_nil open_drop.reload.claimed_at
    assert_includes @ephemerals.last["text"], "The program has ended. Coin drops can't be claimed anymore."
    save_artifact("program_over_refusal", @ephemerals.last)
  end

  test "no drops are made before launch" do
    start_huddle(participants: %w[UALICE UBOB], started: 20.minutes.ago)
    huddle = SlackHuddle.find_by!(room_id: "R1")
    huddle.update!(next_drop_at: 1.minute.ago)
    stub_huddle_history(participants: %w[UALICE UBOB])
    Setting.current.update!(launch_stage: "rsvp")
    Setting.current.update_columns(slack_messages_until_drop: 1)

    perform_enqueued_jobs do
      SlackHuddleDropJob.perform_now(huddle.id)
      post_event(message_event(user: "UBOB", ts: "1700000400.000001"))
    end

    assert_empty SlackDrop.all
    assert_empty @posted
  end

  test "the same message repeated in a burst counts once toward a drop" do
    Setting.current.update_columns(slack_messages_until_drop: 300)
    original_cache = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new

    perform_enqueued_jobs do
      4.times { |i| post_event(message_event(user: "UBOB", ts: "1700000300.00000#{i}", text: "free coins pls")) }
      post_event(message_event(user: "UBOB", ts: "1700000300.000005", text: "  FREE coins   PLS "))
      post_event(message_event(user: "UALICE", ts: "1700000300.000006", text: "free coins pls"))
      post_event(message_event(user: "UBOB", ts: "1700000300.000007", text: "something else"))
    end

    assert_equal 3, Setting.current.slack_messages_since_drop

    travel SlackDrop::REPEAT_WINDOW + 1.second do
      post_event(message_event(user: "UBOB", ts: "1700000300.000008", text: "free coins pls"))
    end
    assert_equal 4, Setting.current.slack_messages_since_drop
  ensure
    Rails.cache = original_cache
  end

  test "one person's distinct messages count at most five a minute toward a drop" do
    Setting.current.update_columns(slack_messages_until_drop: 300)
    original_cache = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new

    travel_to Time.zone.at(1_800_000_000) do
      8.times { |i| post_event(message_event(user: "UBOB", ts: "1700000400.00000#{i}")) }
      post_event(message_event(user: "UALICE", ts: "1700000400.000009"))
      assert_equal 6, Setting.current.slack_messages_since_drop

      travel 1.minute
      post_event(message_event(user: "UBOB", ts: "1700000460.000001"))
      assert_equal 7, Setting.current.slack_messages_since_drop
    end
    save_artifact("per_user_rate", Setting.current.slice(:slack_messages_since_drop))
  ensure
    Rails.cache = original_cache
  end

  test "a drop left unclaimed for 24 hours can't be claimed" do
    alice = create_user(slack_id: "UALICE")
    drop = message_drop("1700000500.000001")
    drop.update_columns(created_at: (SlackDrop::CLAIMABLE_FOR + 1.minute).ago)

    perform_enqueued_jobs { claim(drop, "UALICE") }

    assert_nil drop.reload.claimed_at
    assert_equal 0, alice.ledger_entries.slack_drop.count
    assert_includes @ephemerals.last["text"], "expired"
    save_artifact("expired_claim", @ephemerals.last)
  end

  private

  def slack_ok(**body)
    { status: 200, body: { ok: true, **body }.to_json, headers: { "Content-Type" => "application/json" } }
  end

  def signed_headers(body, at: Time.current)
    timestamp = at.to_i.to_s
    digest = OpenSSL::HMAC.hexdigest("SHA256", SECRET, "v0:#{timestamp}:#{body}")
    { "X-Slack-Request-Timestamp" => timestamp, "X-Slack-Signature" => "v0=#{digest}" }
  end

  def post_event(event, wrap: true, at: Time.current)
    payload = wrap ? { type: "event_callback", event_id: SecureRandom.hex(4), event: event } : event
    body = payload.to_json
    post "/webhooks/slack/events", params: body,
                                   headers: { "Content-Type" => "application/json" }.merge(signed_headers(body, at: at))
  end

  def claim(drop, slack_id)
    payload = {
      type: "block_actions",
      user: { id: slack_id },
      channel: { id: drop.channel_id },
      container: { message_ts: drop.message_ts, thread_ts: drop.thread_ts },
      actions: [ { action_id: SlackDrop::CLAIM_ACTION, value: drop.id.to_s } ]
    }
    body = URI.encode_www_form(payload: payload.to_json)
    post "/webhooks/slack/interactions", params: body,
                                         headers: { "Content-Type" => "application/x-www-form-urlencoded" }
                                                    .merge(signed_headers(body))
  end

  def room(participants:, started: Time.current, has_ended: false)
    { id: "R1", date_start: started.to_i, date_end: has_ended ? Time.current.to_i : 0,
      participants: participants, has_ended: has_ended, channels: [ CHANNEL ] }
  end

  def start_huddle(participants:, started:)
    post_event({ type: "message", subtype: "huddle_thread", channel: CHANNEL, user: participants.first,
                 ts: "1700000000.000100", room: room(participants: participants, started: started) })
  end

  def update_huddle(participants:, has_ended: false)
    post_event({ type: "message", subtype: "message_changed", channel: CHANNEL,
                 message: { subtype: "huddle_thread", ts: "1700000000.000100",
                            room: room(participants: participants, has_ended: has_ended) } })
  end

  def stub_huddle_history(participants:, has_ended: false)
    stub_slack("conversations.history", ok: true, messages: [
      { type: "message", subtype: "huddle_thread", ts: "1700000000.000100",
        room: room(participants: participants, has_ended: has_ended) }
    ])
  end

  def huddle_drop(participants:)
    huddle = SlackHuddle.create!(channel_id: CHANNEL, room_id: "R1", thread_ts: "1700000000.000100",
                                 participants: participants.transform_values(&:iso8601))
    SlackDrop.create!(kind: :huddle, slack_huddle: huddle, channel_id: CHANNEL,
                      thread_ts: huddle.thread_ts, message_ts: "1700000050.000001", coins: 2,
                      text: "Oh! Someone dropped 2 coins.")
  end

  def message_drop(message_ts)
    SlackDrop.create!(kind: :messages, channel_id: CHANNEL, message_ts: message_ts, coins: 2)
  end

  def message_event(user:, ts:, channel: CHANNEL, bot_id: nil, text: "hi #{ts}")
    { type: "message", channel: channel, user: user, text: text, ts: ts, bot_id: bot_id }.compact
  end

  def save_artifact(name, content, ext: "json")
    FileUtils.mkdir_p(ARTIFACTS)
    File.write(ARTIFACTS.join("#{name}.#{ext}"), ext == "json" ? JSON.pretty_generate(content) : content)
  end
end
