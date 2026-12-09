# frozen_string_literal: true

require "test_helper"

# Ways the hold could go wrong: extras spendable before any approval, an approval not releasing its 15%,
# a reversed approval pushing the member into debt, onboarding or admin coins being held, or the SQL and
# Airtable copies of the balance disagreeing with User#spendable_coins.
class ExtrasHoldTest < ActionDispatch::IntegrationTest
  setup do
    @item = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun)
    @item.shop_item_regions.create!(region: :usa, hours: 1)
    @price = @item.price_in("usa")
    @member = create_user(address_line_1: "1 Crossroads Way", country: "US")
    LedgerEntry.grant!(user: @member, kind: :rainbow_pot)
    LedgerEntry.grant!(user: @member, kind: :slack_drop, coins: 20)
    sign_in_as(@member)
  end

  test "extras are held until approved shipping coins cover them, and a reversal re-holds without debt" do
    extras = LedgerEntry::COIN_VALUES.fetch("rainbow_pot") + 20
    assert_equal extras, @member.reload.coins
    assert_equal extras, @member.held_coins
    assert_equal 0, @member.spendable_coins
    assert_balance_copies_agree

    get overview_path
    assert_select ".balance-popover__row", text: /Held.*#{extras}/m
    order!
    assert_empty @member.shop_orders

    approval = LedgerEntry.grant!(user: @member, kind: :approved, coins: 100)
    @member.reload
    assert_equal extras - 15, @member.held_coins
    assert_equal 100 + 15, @member.spendable_coins
    assert_balance_copies_agree

    order!
    assert_equal 1, @member.shop_orders.count

    LedgerEntry.reverse!(approval, actor: create_user(admin: true), reason: "Double dipped.")
    @member.reload
    assert_equal 0, @member.spendable_coins
    assert_equal extras - @price, @member.held_coins
    assert_not @member.in_debt?
    assert_not User.in_debt.exists?(@member.id)
    assert_balance_copies_agree

    get coins_path
    assert_includes response.body, "#{extras - @price} held"
    File.write(Rails.root.join("tmp/screenshots/extras_hold_coins.html"), response.body)
  end

  test "onboarding and admin coins stay spendable with nothing approved" do
    LedgerEntry.grant!(user: @member, kind: :onboarding_completed)
    LedgerEntry.grant!(user: @member, kind: :granted, coins: 5, reason: "Helped at the hackathon.",
                       actor: create_user(admin: true))

    assert_equal LedgerEntry::COIN_VALUES.fetch("onboarding_completed") + 5, @member.reload.spendable_coins
    assert_balance_copies_agree
  end

  private

  def order!
    post shop_orders_path, params: { item_id: @item.id, region: "usa", quantity: 1, address_confirm: "1" }
    @member.reload
  end

  def assert_balance_copies_agree
    assert_equal @member.spendable_coins, User.with_spendable_coins.find(@member.id).selected_spendable_coins
    assert_equal @member.spendable_coins, Airtable::UserRow::Lookup.new([ @member ]).coins(@member)
  end
end
