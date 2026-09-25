# frozen_string_literal: true

require "application_system_test_case"

class AdminSlackDropsTest < ApplicationSystemTestCase
  CHANNEL = "CVOYAGE"

  setup do
    Rails.application.config.slack.drops_channel_id = CHANNEL
    @hornet = create_user(name: "Hornet", username: "hornet", slack_id: "UHORNET")
    @huddle = SlackHuddle.create!(channel_id: CHANNEL, room_id: "R1", thread_ts: "1700000000.000100",
                                  participants: { "UHORNET" => 20.minutes.ago.iso8601 },
                                  next_drop_at: 40.minutes.from_now)
    @claimed = SlackDrop.create!(kind: :huddle, slack_huddle: @huddle, channel_id: CHANNEL, coins: 2,
                                 thread_ts: @huddle.thread_ts, message_ts: "1700000900.000200",
                                 text: "I found 2 coins while counting the luggage.",
                                 claimed_by: @hornet, claimed_at: 1.hour.ago, created_at: 61.minutes.ago)
    @open = SlackDrop.create!(kind: :messages, channel_id: CHANNEL, coins: 2, message_ts: "1700001800.000300",
                              text: "A seagull just flew past and dropped 2 coins in the channel.")
    create_user(name: "Zote", username: "zote", slack_drops_disabled_at: 1.day.ago)
    Setting.current.update_columns(slack_messages_since_drop: 120, slack_messages_until_drop: 300)
  end

  teardown { Rails.application.config.slack.drops_channel_id = nil }

  test "an admin sees drop history with Slack links and who claimed each drop" do
    sign_in_as create_user(name: "Iselda", admin: true)
    visit admin_slack_drops_path

    assert_text "I found 2 coins while counting the luggage."
    assert_link "@hornet", href: admin_user_path(@hornet)
    assert_selector "a[href='https://hackclub.slack.com/archives/#{CHANNEL}/p1700000900000200" \
                    "?thread_ts=1700000000.000100&cid=#{CHANNEL}']", text: "Open in Slack"
    assert_selector "a[href='https://hackclub.slack.com/archives/#{CHANNEL}/p1700001800000300']"
    assert_text "Unclaimed"
    assert_text "120 of 300"
    assert_link "@zote"
    screenshot "admin_slack_drops"

    click_on "Unclaimed", match: :first
    assert_text "A seagull just flew past"
    assert_no_text "counting the luggage"
  end

  test "the page is linked from the admin nav and closed to participants" do
    sign_in_as create_user(name: "Iselda", admin: true)
    visit admin_root_path
    click_on "Slack drops", match: :first
    assert_current_path admin_slack_drops_path

    sign_in_as create_user(name: "Quirrel")
    visit admin_slack_drops_path
    assert_no_text "counting the luggage"
  end
end
