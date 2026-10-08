# frozen_string_literal: true

require "test_helper"

class ShopOrderTest < ActiveSupport::TestCase
  setup do
    @user = create_user(address_line_1: "1 Crossroads Way")
    LedgerEntry.grant!(user: @user, kind: :granted, coins: 1_000, reason: "Test funds")
    @item = ShopItem.create!(name: "Test Shark", tier: :small)
    @item.shop_item_regions.create!(region: :usa, hours: 6)
    @item.shop_item_regions.create!(region: :india, hours: 0,
                                    unavailable_reason: "BANNED - test")
  end

  test "placing an order snapshots the price and holds the coins" do
    order = ShopOrder.place(user: @user, item: @item, region: "usa", quantity: 2)

    assert order.persisted?
    assert_equal 39, order.unit_coins
    assert_equal 78, order.total_coins
    assert_equal 922, @user.reload.spendable_coins
    assert_equal 1_000, @user.coins
  end

  test "a refund releases the hold and refuses to run twice" do
    order = ShopOrder.place(user: @user, item: @item, region: "usa", quantity: 1)

    assert order.refund!(actor: nil)
    assert_equal 1_000, @user.reload.spendable_coins
    assert_not order.refund!(actor: nil), "a second refund should do nothing"
  end

  test "an order is refused when the region has a ban verdict" do
    order = ShopOrder.place(user: @user, item: @item, region: "india", quantity: 1)

    assert_not order.persisted?
    assert_match(/does not ship/, order.errors.full_messages.to_sentence)
  end

  test "an order is refused when the coins will not cover it" do
    order = ShopOrder.place(user: @user, item: @item, region: "usa", quantity: 26)

    assert_not order.persisted?
    assert_match(/cost 1014 coins/, order.errors.full_messages.to_sentence)
  end

  test "stock counts down on purchase and back up on refund" do
    @item.update!(stock: 2)

    first = ShopOrder.place(user: @user, item: @item, region: "usa", quantity: 1)
    assert first.persisted?
    assert_equal 1, @item.reload.stock

    second = ShopOrder.place(user: @user, item: @item, region: "usa", quantity: 2)
    assert_not second.persisted?
    assert_match(/Only 1 left/, second.errors.full_messages.to_sentence)

    first.refund!(actor: nil)
    assert_equal 2, @item.reload.stock
  end

  test "an active sale overrides the price and an expired one does not" do
    @item.shop_sales.create!(coins: 100, label: "Flash",
                             starts_at: 1.hour.ago, ends_at: 1.hour.from_now)
    assert_equal 100, @item.price_in("usa")

    @item.shop_sales.first.update!(ends_at: 1.minute.ago)
    assert_equal 39, @item.price_in("usa")
  end

  test "a price on a half coin rounds down" do
    @item.shop_item_regions.create!(region: :uk, hours: 11)

    assert_equal 71, @item.price_in("uk")
    assert_equal 71, ShopItem.coins_for_hours(11)
  end

  test "fulfil stamps who and when, and only once" do
    admin = create_user(role: :admin)
    order = ShopOrder.place(user: @user, item: @item, region: "usa", quantity: 1)

    assert order.fulfil!(actor: admin)
    assert order.fulfilled?
    assert_not order.fulfil!(actor: admin), "a fulfilled order cannot be fulfilled again"
  end

  test "option labels are snapshotted from values that belong to the item" do
    option = @item.shop_item_options.create!(name: "Colour")
    blue = option.shop_option_values.create!(label: "Blue")
    option.shop_option_values.create!(label: "Hidden Blue", available: false)
    other = ShopItem.create!(name: "Other", tier: :micro)
    stray = other.shop_item_options.create!(name: "Size")
    stray_value = stray.shop_option_values.create!(label: "XL")

    order = ShopOrder.place(user: @user, item: @item, region: "usa", quantity: 1,
                            option_value_ids: [ blue.id, stray_value.id ])

    assert_equal [ "Blue" ], order.option_values
  end

  test "a gemmed item charges gems on top of the coins" do
    @item.update!(gem_cost: 1)
    LedgerEntry.grant!(user: @user, kind: :high_quality, source: @item)

    order = ShopOrder.place(user: @user, item: @item, region: "usa", quantity: 1)

    assert order.persisted?
    assert_equal 39, order.total_coins
    assert_equal 1, order.unit_gems
    assert_equal 1, order.total_gems
    assert_equal 0, @user.reload.spendable_gems
    assert_equal 1, @user.gems
    assert_equal "39 coins and 1 gem", order.price_line
  end

  test "an order is refused when the gems will not cover it, and says so" do
    @item.update!(gem_cost: 2)

    order = ShopOrder.place(user: @user, item: @item, region: "usa", quantity: 1)

    assert_not order.persisted?
    assert_match(/cost 2 gems\. You only have 0 gems/, order.errors.full_messages.to_sentence)
    assert_no_match(/coins/, order.errors.full_messages.to_sentence)
  end

  test "a refund releases the gems as well as the coins" do
    @item.update!(gem_cost: 1)
    LedgerEntry.grant!(user: @user, kind: :high_quality, source: @item)
    order = ShopOrder.place(user: @user, item: @item, region: "usa", quantity: 1)

    assert order.refund!(actor: nil)
    assert_equal 1, @user.reload.spendable_gems
  end

  test "buying outside the home region is refused without an address in that region" do
    @user.update!(country: "Germany")

    order = ShopOrder.place(user: @user, item: @item, region: "usa", quantity: 1,
                            user_note: "Ship to my cousin: 1 Main St, Springfield, USA")

    assert_not order.persisted?
    assert_match(/Add a shipping address in USA/, order.errors.full_messages.to_sentence)
  end

  test "buying outside the home region ships to the typed address, and flags for fulfilment" do
    @user.update!(country: "Germany")

    order = ShopOrder.place(user: @user, item: @item, region: "usa", quantity: 1,
                            shipping_address: " 1 Main St, Springfield, USA ")

    assert order.persisted?
    assert_equal "1 Main St, Springfield, USA", order.shipping_address
    assert order.region_mismatch?
  end

  test "an unmapped or blank country counts as the USA region" do
    order = ShopOrder.place(user: @user, item: @item, region: "usa", quantity: 1)

    assert order.persisted?
    assert_not order.region_mismatch?
  end
end
