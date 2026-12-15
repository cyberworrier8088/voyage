# frozen_string_literal: true

require "test_helper"

class TbhHeartbeatClicksTest < ActionDispatch::IntegrationTest
  START = Time.utc(2026, 12, 15, 12, 0, 0)

  setup do
    @clicker = create_user(username: "clicker")
    sign_in_as(@clicker)
    travel_to START
    @game = @clicker.create_tbh_game!(producers: { "pile" => 10 }, synced_at: START)
    at 1
    sync 0
  end

  test "a heartbeat just before a click sync doesn't drop the clicks" do
    at 10.5
    post heartbeat_path, params: { path: "/projects" }
    assert_response :no_content
    assert_in_delta 105, @game.reload.bank, 0.01
    assert_equal START + 10.5, @game.synced_at

    at 11
    clicks = @game.manual_clicks
    sync 50
    assert_equal clicks + 50, @game.reload.manual_clicks
    assert_in_delta 110 + 50 * @game.click_power, @game.bank, 0.01
  end

  test "a sync can't claim more than 20 clicks per second since the last claim, over at most 30 seconds" do
    at 6
    post heartbeat_path, params: { path: "/projects" }
    at 11
    sync 10_000
    assert_equal 10 * TbhGame::CLICKS_PER_SECOND + TbhGame::CLICK_SLACK, @game.reload.manual_clicks

    at 611
    post heartbeat_path, params: { path: "/projects" }
    at 1211
    clicks = @game.reload.manual_clicks
    sync 10_000
    assert_equal clicks + TbhGame::CLICK_WINDOW.to_i * TbhGame::CLICKS_PER_SECOND + TbhGame::CLICK_SLACK,
                 @game.reload.manual_clicks
  end

  test "back-to-back syncs can't both claim a full window, with or without a heartbeat between them" do
    at 31
    sync 10_000
    full = TbhGame::CLICK_WINDOW.to_i * TbhGame::CLICKS_PER_SECOND + TbhGame::CLICK_SLACK
    assert_equal full, @game.reload.manual_clicks

    sync 10_000
    assert_equal full + TbhGame::CLICK_SLACK, @game.reload.manual_clicks

    post heartbeat_path, params: { path: "/projects", clicks: 10_000 }
    assert_equal full + TbhGame::CLICK_SLACK, @game.reload.manual_clicks, "a heartbeat claims no clicks"
    sync 10_000
    assert_equal full + TbhGame::CLICK_SLACK * 2, @game.reload.manual_clicks

    at 30
    sync 10_000
    assert_equal full + TbhGame::CLICK_SLACK * 3, @game.reload.manual_clicks, "a clock that went backwards"
    File.write(Rails.root.join("tmp/tbh-heartbeat-clicks.json"), response.body)
  end

  private

  def at(seconds) = travel_to(START + seconds, with_usec: true)

  def sync(clicks)
    post tbh_sync_path, params: { clicks: clicks }, as: :json
    assert_response :success
  end
end
