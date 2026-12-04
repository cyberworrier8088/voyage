# frozen_string_literal: true

require "test_helper"

class ShopOrderReviewTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    @item = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun, stock: 5)
    @item.shop_item_regions.create!(region: :usa, hours: 1)
  end

  def buyer(**attrs)
    create_veteran(address_line_1: "1 Crossroads Way", country: "US", **attrs)
  end

  def order!
    post shop_orders_path, params: { item_id: @item.id, region: "usa", quantity: 1 }
  end

  test "an order needs a verified ID and no Hackatime ban" do
    unverified = buyer(ysws_eligible: false)
    sign_in_as unverified, verification_status: "needs_submission", ysws_eligible: false
    order!
    assert_empty unverified.shop_orders
    assert_match(/verify your identity/i, flash[:alert])

    ineligible = buyer(ysws_eligible: false)
    sign_in_as ineligible, verification_status: "ineligible", ysws_eligible: false
    order!
    assert_empty ineligible.shop_orders

    banned = buyer(hackatime_trust_level: User::HACKATIME_BANNED_LEVEL)
    sign_in_as banned
    order!
    assert_empty banned.shop_orders
  end

  test "a verified member who aged out can still spend what they earned" do
    aged_out = buyer(ysws_eligible: false, aged_out: true)
    sign_in_as aged_out, verification_status: "verified", ysws_eligible: false
    order!
    assert aged_out.shop_orders.sole.placed?
  end

  test "the item page explains the refusal instead of offering a form that will fail" do
    sign_in_as buyer(ysws_eligible: false), verification_status: "needs_submission", ysws_eligible: false
    get shop_item_path(@item, region: "usa")
    assert_select "#shop_order_form", count: 0
    assert_select "p", text: /verify your identity/i

    sign_in_as buyer(ysws_eligible: false), verification_status: "pending", ysws_eligible: false
    get shop_item_path(@item, region: "usa")
    assert_select "#shop_order_form"
    assert_select "p", text: /ships once Hack Club Auth verifies your identity/i
  end

  test "open orders go on hold when the buyer is banned, suspended, fails an integrity check or is found ineligible" do
    banned = buyer(hackatime_access_token: "ht")
    suspended = buyer
    failed = buyer
    ineligible = buyer
    [ banned, suspended, failed, ineligible ].each do |member|
      sign_in_as member
      order!
    end

    banned.record_hackatime_trust!(User::HACKATIME_BANNED_LEVEL)
    suspended.suspend!
    project = create_project(user: failed)
    project.record_integrity!(passed: false, reason: "Copied")
    stub_hca_me({ verification_status: "ineligible", ysws_eligible: false })
    RefreshVerificationsJob.perform_now

    [ banned, suspended, failed, ineligible ].each do |member|
      order = member.shop_orders.sole
      assert order.on_hold?, "#{member.email}'s order is #{order.status}"
      assert order.hold_reason.present?
    end
  end

  test "automatic review never overrides a hold a fulfiller already made" do
    @item.update!(auto_approve: true)
    trusted = buyer
    create_project(user: trusted).update_columns(integrity_status: Project.integrity_statuses[:passed])
    sign_in_as trusted
    order!
    order = trusted.shop_orders.sole
    order.hold!(actor: create_user(admin: true))

    ShopAutoApproveJob.perform_now(order.id)
    assert order.reload.on_hold?
  end

  test "an earned reward for a member without a verified ID waits for verification" do
    member = buyer(ysws_eligible: false)
    member.update_columns(verification_status: "pending")
    order = ShopOrder.place_reward!(user: member, item: @item, user_note: nil, admin_note: nil)
    assert order.awaiting_verification?
  end

  test "one member failing the recheck doesn't stop the rest" do
    broken = buyer(ysws_eligible: false)
    broken.update!(hca_access_token: "a")
    broken.update_columns(username: "!")
    assert_not broken.reload.valid?
    fine = buyer(ysws_eligible: false)
    fine.update!(hca_access_token: "b")
    stub_hca_me({ verification_status: "verified", ysws_eligible: true })

    RefreshVerificationsJob.perform_now
    assert fine.reload.identity_verified?
  end

  test "an order from a pending ID waits, then moves on when Hack Club Auth reports the result" do
    waiting = buyer(ysws_eligible: false)
    sign_in_as waiting, verification_status: "pending", ysws_eligible: false
    order!
    order = waiting.shop_orders.sole
    assert order.awaiting_verification?
    assert_equal 4, @item.reload.stock

    stub_hca_me({ verification_status: "verified", ysws_eligible: true })
    RefreshVerificationsJob.perform_now(scope: "waiting")
    assert order.reload.placed?
    assert waiting.reload.identity_verified?

    rejected_buyer = buyer(ysws_eligible: false)
    sign_in_as rejected_buyer, verification_status: "pending", ysws_eligible: false
    coins = rejected_buyer.reload.spendable_coins
    order!
    rejected = rejected_buyer.shop_orders.sole
    assert_operator rejected_buyer.reload.spendable_coins, :<, coins

    stub_hca_me({ verification_status: "ineligible", ysws_eligible: false })
    RefreshVerificationsJob.perform_now(scope: "waiting")
    assert rejected.reload.rejected?
    assert_equal coins, rejected_buyer.reload.spendable_coins
    assert_equal 4, @item.reload.stock
  end

  test "a revoked Hack Club Auth token is dropped and leaves the stored verification alone" do
    member = buyer
    sign_in_as member
    assert member.reload.hca_access_token.present?

    stub_hca_me(status: 401)
    RefreshVerificationsJob.perform_now
    assert_nil member.reload.hca_access_token
    assert member.identity_verified?
  end

  test "orders auto-approve only for trusted buyers of items marked for it" do
    @item.update!(auto_approve: true)

    trusted = buyer
    create_project(user: trusted).update_columns(integrity_status: Project.integrity_statuses[:passed])
    sign_in_as trusted
    perform_enqueued_jobs(only: ShopAutoApproveJob) { order! }
    assert trusted.shop_orders.sole.approved?

    newcomer = buyer
    sign_in_as newcomer
    perform_enqueued_jobs(only: ShopAutoApproveJob) { order! }
    assert newcomer.shop_orders.sole.placed?

    flagged = buyer
    create_project(user: flagged).update_columns(integrity_status: Project.integrity_statuses[:failed])
    sign_in_as flagged
    perform_enqueued_jobs(only: ShopAutoApproveJob) { order! }
    assert flagged.shop_orders.sole.on_hold?
  end

  test "a fulfiller can approve, hold, release and reject orders" do
    member = buyer
    sign_in_as member
    coins = member.reload.spendable_coins
    order!
    order = member.shop_orders.sole

    sign_in_as create_user(admin: true)
    post approve_fulfilment_order_path(order)
    assert order.reload.approved?

    post hold_fulfilment_order_path(order), params: { reason: "Checking the address" }
    assert order.reload.on_hold?
    post fulfil_fulfilment_order_path(order), params: { shop_order: { external_note: "" } }
    assert order.reload.on_hold?, "a held order can't be fulfilled"

    post release_fulfilment_order_path(order)
    assert order.reload.approved?, "a release puts an approved order back to approved"

    post reject_fulfilment_order_path(order), params: { shop_order: { external_note: "Duplicate account" } }
    assert order.reload.rejected?
    assert_equal "Duplicate account", order.external_note
    assert_equal coins, member.reload.spendable_coins
    assert_equal 5, @item.reload.stock

    get fulfilment_root_path(status: "rejected")
    assert_select "td, .card", text: /Pocket Lantern/

    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    get fulfilment_order_path(order)
    File.write(Rails.root.join("tmp/screenshots/shop_order_rejected.html"), response.body)
    assert_match(/Rejected/, response.body)
  end
end
