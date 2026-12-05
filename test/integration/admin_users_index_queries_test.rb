# frozen_string_literal: true

require "test_helper"

class AdminUsersIndexQueriesTest < ActionDispatch::IntegrationTest
  test "the user list runs the same number of queries for one row as for fifty, and shows debt" do
    item = ShopItem.create!(name: "Sticker sheet", tier: :micro, kind: :fun, stock: 500)
    admin = create_user(admin: true, name: "Elderbug")
    sign_in_as admin
    get admin_users_path

    one_row = queries_for_index
    48.times { |n| in_debt(create_user(name: "Bug #{n}"), item, coins: n + 1) }
    in_debt(create_user(name: "Zote", hackatime_start_on: Date.new(2026, 6, 1)), item, coins: 15)

    assert_equal 50, User.count
    assert_equal one_row, queries_for_index
    assert_select "tbody tr", 50
    assert_select ".chip", text: "Owes 15 coins", count: 2
    File.write(Rails.root.join("tmp/screenshots/admin_users_index.html"), response.body)
  end

  private

  def queries_for_index
    ActiveRecord::Base.connection.clear_query_cache
    counter = ActiveRecord::Assertions::QueryAssertions::SQLCounter.new
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { get admin_users_path }
    assert_response :success
    counter.log.size
  end

  def in_debt(user, item, coins:)
    ShopOrder.create!(user: user, shop_item: item, item_name: item.name, quantity: 1, region: "usa",
                      unit_coins: coins, total_coins: coins, unit_gems: 0, total_gems: 0)
  end
end
