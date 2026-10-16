# frozen_string_literal: true

require "test_helper"

# Ways the clicker could be cheated: claiming more clicks than a person could make, being paid
# passive income for longer than the offline cap, buying what the bank can't cover, buying an
# upgrade before it unlocks, or prestiging for nothing.
class TbhTest < ActionDispatch::IntegrationTest
  setup do
    @clicker = create_user(username: "clicker")
    sign_in_as(@clicker)
  end

  test "clicks are capped to a human rate and passive income to the offline cap" do
    freeze_time
    post tbh_sync_path, params: { clicks: 10_000 }, as: :json
    assert_response :success
    game = @clicker.tbh_game
    assert_equal TbhGame::CLICK_SLACK, game.manual_clicks, "a first sync has no elapsed time to click in"

    travel 10.seconds do
      post tbh_sync_path, params: { clicks: 10_000 }, as: :json
      assert_equal TbhGame::CLICK_SLACK * 2 + 10 * TbhGame::CLICKS_PER_SECOND, game.reload.manual_clicks
    end

    game.update!(producers: { "pile" => 10 }, bank: 0)
    travel 3.days do
      post tbh_sync_path, params: { clicks: 0 }, as: :json
      assert_in_delta 10 * TbhGame::OFFLINE_CAP.to_i, game.reload.bank, 1
      assert_equal TbhGame::OFFLINE_CAP.to_i, response.parsed_body.dig("away", "seconds")
    end
  end

  test "the shop sells only what the bank covers and what has unlocked" do
    game = @clicker.create_tbh_game!(bank: 20, synced_at: Time.current)

    post tbh_buy_path, params: { producer: "plush", amount: 10 }, as: :json
    assert_response :unprocessable_content
    assert_equal 0, game.reload.owned("plush")

    post tbh_buy_path, params: { producer: "plush" }, as: :json
    assert_response :success
    assert_equal 1, game.reload.owned("plush")
    assert_in_delta 5, game.bank, 0.01
    assert_equal "available", response.parsed_body.dig("state", "upgrades", "plush_1")
    assert_equal 18, response.parsed_body.dig("state", "producers", "plush", "cost")

    post tbh_buy_path, params: { upgrade: "plush_1" }, as: :json
    assert_response :unprocessable_content, "150 tbhs is more than the bank holds"

    game.update!(bank: 1_000)
    post tbh_buy_path, params: { upgrade: "pile_1" }, as: :json
    assert_response :unprocessable_content, "no pile is owned yet"
    post tbh_buy_path, params: { upgrade: "plush_1" }, as: :json
    assert_response :success
    assert_equal [ "plush_1" ], game.reload.upgrades
    assert_in_delta 0.2, game.rate, 0.001
    File.write(Rails.root.join("tmp/tbh-buy.json"), response.body)
  end

  test "prestige needs a cube of a million lifetime tbhs and keeps the lifetime score" do
    game = @clicker.create_tbh_game!(bank: 5, lifetime: 999_999, producers: { "plush" => 3 }, upgrades: [ "plush_1" ], synced_at: Time.current)
    post tbh_prestige_path, as: :json
    assert_response :unprocessable_content

    game.update!(lifetime: 8_000_000)
    post tbh_prestige_path, params: { leaderboard: true }, as: :json
    assert_response :success
    game.reload
    assert_equal 2, game.prestige
    assert_equal 0, game.bank
    assert_empty game.producers
    assert_empty game.upgrades
    assert_in_delta 1.2, game.click_power, 0.001
    board = response.parsed_body["leaderboard"]
    assert_equal 1, board["rank"]
    assert_equal "@clicker", board["rows"].first["name"]
    assert board["rows"].first["me"]
  end

  test "the islet address renders the map focused on it without querying the leaderboard" do
    rival = create_user(username: "rival")
    rival.create_tbh_game!(lifetime: 2_500_000, prestige: 1)

    queries = []
    callback = ->(*, payload) { queries << payload[:sql] if payload[:sql].include?("tbh_games") }
    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { get "/map/tbh" }
    assert_response :success
    assert_equal 1, queries.size, queries.join("\n")
    assert_select ".overview[data-explore-focus-value=tbh]"
    assert_select ".map-panel[data-region=tbh] .tbh-board__row", count: 0
    assert_select ".tbh-board__me[hidden]"
    assert_select ".tbh-shop__row[data-upgrade=plush_1][hidden]"
    assert_select ".map-tbh image[href*='tbh.webp']"

    post tbh_sync_path, params: { leaderboard: true }, as: :json
    row = response.parsed_body["leaderboard"]["rows"].first
    assert_equal [ "@rival", 1, "/u/rival" ], row.values_at("name", "prestige", "url")
    assert_not row["me"]
  end

  test "an idle sync without clicks or income doesn't write" do
    game = @clicker.create_tbh_game!(synced_at: 1.minute.ago)
    post tbh_sync_path, as: :json
    assert_response :success
    assert_in_delta 1.minute.ago, game.reload.synced_at, 2
  end
end
