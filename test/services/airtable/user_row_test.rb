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

    test "every column an email reads is named Loops - <property>, which is all Email Tools copies to Loops" do
      row = UserRow.for(create_user)
      prefixed, plain = row.keys.partition { |name| name.start_with?(Schema.loops_column("voyage")) }

      assert_equal [ "User ID", "Email", "Slack ID", "Country", "Birthday", "Suspended At" ], plain
      assert_includes prefixed, Schema.loops_column("voyageFirstName")
      LoopsEvent.properties.each { |property| assert_includes prefixed, Schema.loops_column(property) }
      assert_equal Schema.user_fields.map { |field| field[:name] }.sort, row.keys.sort
    end

    test "the first name is never blank, because Loops skips an email whose tag has no value" do
      name = ->(user) { UserRow.for(user)[Schema.loops_column("voyageFirstName")] }

      assert_equal "Nova", name.(create_user(first_name: "Nova", name: "Maker One"))
      assert_equal "Maker", name.(create_user(first_name: nil, name: "Maker One"))
      assert_equal "tiso", name.(create_user(first_name: nil, name: "", username: "tiso"))
      assert_equal "fellow traveller", name.(create_user(first_name: nil, name: "", username: nil))
    end

    test "a row carries the coin balance and the newest draft, and leaves the tutorial project out" do
      user = create_veteran
      create_tutorial_project(user)
      travel_to(2.days.ago) { create_project(user: user, title: "Older Draft") }
      draft = create_project(user: user, title: "Tide Clock")
      draft.hackatime_links.first.update!(counted_seconds: (3.6 * 3600).to_i)
      create_shipped_project(user: user, title: "Shipped Thing")

      row = UserRow.for(user.reload)

      assert_equal user.spendable_coins, row[Schema.loops_column("voyageCoins")]
      assert_equal "Tide Clock", row[Schema.loops_column("voyageDraftTitle")]
      assert_equal 4, row[Schema.loops_column("voyageDraftHours")]

      FileUtils.mkdir_p(Rails.root.join("tmp/screenshots/email-merge-fields"))
      File.write(Rails.root.join("tmp/screenshots/email-merge-fields/user-row.json"), JSON.pretty_generate(row))
    end

    test "a member with no draft has an empty draft title and hours" do
      row = UserRow.for(create_user)

      assert_nil row[Schema.loops_column("voyageDraftTitle")]
      assert_nil row[Schema.loops_column("voyageDraftHours")]
    end

    test "audience columns hold the time each state began and are empty outside it" do
      newcomer = travel_to(5.days.ago) { create_user(onboarding_step: :character) }
      buyer = create_veteran
      item = ShopItem.create!(name: "Trail cap", status: :hidden)
      waiting = travel_to(2.days.ago) do
        ShopOrder.create!(user: buyer, shop_item: item, item_name: item.name, quantity: 1,
                          status: :awaiting_verification, region: "usa",
                          unit_coins: 0, total_coins: 0, unit_gems: 0, total_gems: 0)
      end
      stickers = ShopOrder.create!(user: buyer, shop_item: create_tutorial_reward, item_name: "Tutorial stickers",
                                   quantity: 1, status: :placed, region: "usa",
                                   unit_coins: 0, total_coins: 0, unit_gems: 0, total_gems: 0)
      field = ->(name) { "#{Schema.prefix} - #{name}" }

      row = UserRow.for(newcomer)
      assert_equal newcomer.created_at.utc.iso8601, row[field.("voyageOnboardingUnfinished")]
      assert_nil row[field.("voyageAwaitingVerification")]
      assert_nil row[field.("voyageTutorialStickersOrdered")]

      row = UserRow.for(buyer)
      assert_nil row[field.("voyageOnboardingUnfinished")]
      assert_equal waiting.created_at.utc.iso8601, row[field.("voyageAwaitingVerification")]
      assert_equal stickers.created_at.utc.iso8601, row[field.("voyageTutorialStickersOrdered")]

      stickers.update!(status: :awaiting_verification)
      assert_nil UserRow.for(buyer)[field.("voyageTutorialStickersOrdered")]

      buyer.suspend!
      assert_nil UserRow.for(buyer.reload)[field.("voyageAwaitingVerification")]
    end

    test "audience columns stay empty for states older than the look-back, so the first sync doesn't email old accounts" do
      long_ago = (UserRow::LOOK_BACK + 1.day).ago
      stalled = travel_to(long_ago) { create_user(onboarding_step: :character) }
      buyer = create_veteran
      travel_to(long_ago) do
        ShopOrder.create!(user: buyer, shop_item: create_tutorial_reward, item_name: "Tutorial stickers",
                          quantity: 1, status: :placed, region: "usa",
                          unit_coins: 0, total_coins: 0, unit_gems: 0, total_gems: 0)
        ShopOrder.create!(user: buyer, shop_item: ShopItem.create!(name: "Trail cap", status: :hidden),
                          item_name: "Trail cap", quantity: 1, status: :awaiting_verification, region: "usa",
                          unit_coins: 0, total_coins: 0, unit_gems: 0, total_gems: 0)
      end

      assert_nil UserRow.for(stalled)["#{Schema.prefix} - voyageOnboardingUnfinished"]
      row = UserRow.for(buyer)
      assert_nil row["#{Schema.prefix} - voyageAwaitingVerification"]
      assert_nil row["#{Schema.prefix} - voyageTutorialStickersOrdered"]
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
