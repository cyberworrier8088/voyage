# frozen_string_literal: true

require "test_helper"

module Airtable
  class UserRowTest < ActiveSupport::TestCase
    test "a milestone reports when it was reached" do
      user = create_user
      entry = travel_to(3.days.ago) { LedgerEntry.grant!(user: user, kind: :shipped) }

      assert_equal entry.created_at.utc.iso8601,
                   UserRow.for(user)[Schema.field_name(Quests.find("ship_one"))]
    end

    test "milestone and win-back columns carry the programme prefix and identity columns do not" do
      row = UserRow.for(create_user)
      prefixed, plain = row.keys.partition { |name| name.start_with?("#{Schema.prefix} - ") }

      assert_equal Quests.synced.length + WinBack::TRIGGERS.length, prefixed.length
      assert_equal [ "User ID", "Email", "Slack ID", "Country", "Birthday", "Suspended At" ], plain
    end

    test "a transaction names its user by the same User ID the Users table does" do
      user = create_user
      item = ShopItem.create!(name: "Trail cap", status: :hidden)
      order = ShopOrder.create!(user: user, shop_item: item, item_name: item.name,
                                quantity: 1, status: :placed, region: "usa",
                                unit_coins: 0, total_coins: 0, unit_gems: 0, total_gems: 0)

      assert_equal UserRow.for(user)[Schema::USER_KEY], TransactionRow.for(order)[Schema::USER_KEY]
    end
  end
end
