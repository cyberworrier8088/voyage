# frozen_string_literal: true

require "test_helper"

class StaffRecoveryTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    @admin = create_user(admin: true, name: "Elderbug")
    @item = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun, stock: 5)
    @item.shop_item_regions.create!(region: :usa, hours: 1)
  end

  def dms_from
    already = enqueued_jobs.size
    yield
    enqueued_jobs.drop(already)
                 .select { |job| job["job_class"] == "SlackDmJob" }
                 .map { |job| job["arguments"].first.symbolize_keys }
  end

  def approved_project(integrity: :pending)
    project = create_shipped_project
    project.update_columns(fraud_project_id: "joe-1", integrity_status: Project.integrity_statuses[integrity])
    record_ship_hours(project, seconds: 4 * 3600)
    reviewer = create_reviewer
    project.approve!(reviewer: reviewer, message: "Good.", justification: "Solid.",
                     hours: project.next_hour_review(reviewer: reviewer))
    project.reload
  end

  def order!(buyer, status:, **attrs)
    ShopOrder.create!(user: buyer, shop_item: @item, item_name: @item.name, quantity: 1, status: status,
                      region: "usa", unit_coins: 10, total_coins: 10, unit_gems: 0, total_gems: 0, **attrs)
  end

  def save_body(name)
    path = Rails.root.join("tmp/screenshots/staff-recovery/#{name}.html")
    FileUtils.mkdir_p(path.dirname)
    File.write(path, response.body)
  end

  test "an admin releases a payout held by the integrity check, with a reason" do
    project = approved_project
    assert project.awaiting_release?
    sign_in_as @admin

    get admin_project_path(project)
    assert_select "form[action=?]", release_admin_project_path(project)

    post release_admin_project_path(project), params: { reason: " " }
    assert_nil project.reload.released_at

    post release_admin_project_path(project), params: { reason: "Fraud team cleared it on Slack." }
    assert_redirected_to admin_project_path(project)
    assert project.reload.released_at
    assert LedgerEntry.exists?(user: project.user, kind: :approved, source: project)

    get admin_audit_log_path
    assert_select ".audit-row", text: /Released a held reward.*Fraud team cleared it on Slack\./m
  end

  test "an admin reopens a rejected submission into the review queue" do
    project = create_shipped_project
    reviewer = create_reviewer(name: "Iselda")
    project.reject!(reviewer: reviewer, reason: "The demo link is dead.")
    sign_in_as @admin

    get admin_project_path(project)
    assert_select "form[action=?]", reopen_admin_project_path(project)

    post reopen_admin_project_path(project), params: { reason: "" }
    assert project.reload.rejected?

    post reopen_admin_project_path(project), params: { reason: "The demo was up; the reviewer's network was down." }
    assert_redirected_to admin_project_path(project)
    project.reload
    assert project.submitted?
    assert project.current_ship_snapshot.pending?
    assert project.events.internal.where("body LIKE ?", "%reviewer's network was down%").exists?

    get admin_audit_log_path
    assert_select ".audit-row", text: /Reopened a rejected project.*network was down/m
    save_body("reopen-audit-log")

    sign_in_as reviewer
    get review_project_path(project)
    assert_select "select[name=review_kind] option[value=approve]"
  end

  test "reopen refuses a rejection left by a reverted approval" do
    project = approved_project(integrity: :passed)
    project.revert!(actor: @admin, reason: "Copied from a tutorial.")
    assert project.reload.rejected?
    sign_in_as @admin

    post reopen_admin_project_path(project), params: { reason: "Undo." }
    assert project.reload.rejected?
    assert_predicate flash[:alert], :present?
  end

  test "only admins can release or reopen" do
    held = approved_project
    rejected = create_shipped_project
    rejected.reject!(reviewer: create_reviewer, reason: "The demo link is dead.")
    sign_in_as create_reviewer

    post release_admin_project_path(held), params: { reason: "Looks fine." }
    assert_response :not_found
    post reopen_admin_project_path(rejected), params: { reason: "Looks fine." }
    assert_response :not_found
    assert_nil held.reload.released_at
    assert rejected.reload.rejected?
  end

  test "an admin can't release the held payout on their own project" do
    project = approved_project
    project.update_columns(user_id: @admin.id)
    sign_in_as @admin

    post release_admin_project_path(project), params: { reason: "Fraud team cleared it on Slack." }

    assert_redirected_to admin_project_path(project)
    assert_equal "You can't change the review of your own project.", flash[:alert]
    assert_nil project.reload.released_at
  end

  test "an admin can't reopen the rejection of their own project" do
    project = create_shipped_project(user: @admin)
    project.reject!(reviewer: create_reviewer, reason: "The demo link is dead.")
    sign_in_as @admin

    post reopen_admin_project_path(project), params: { reason: "I fixed the demo." }

    assert_redirected_to admin_project_path(project)
    assert_equal "You can't change the review of your own project.", flash[:alert]
    assert project.reload.rejected?
  end

  test "refunding a fulfilled order returns the coins but leaves stock alone" do
    buyer = create_veteran(address_line_1: "1 Crossroads Way", country: "US")
    before = buyer.spendable_coins
    sign_in_as buyer
    post shop_orders_path, params: { item_id: @item.id, region: "usa", quantity: 1 }
    order = buyer.shop_orders.sole
    assert_equal 4, @item.reload.stock

    sign_in_as @admin
    post fulfil_fulfilment_order_path(order), params: { shop_order: { external_note: "" } }
    assert order.reload.fulfilled?

    get fulfilment_order_path(order)
    assert_select "form[action=?][data-turbo-confirm*=?]", refund_fulfilment_order_path(order), "stock"

    post refund_fulfilment_order_path(order), params: { shop_order: { external_note: "Lost in the post." } }
    assert order.reload.refunded?
    assert_equal 4, @item.reload.stock
    assert_equal before, buyer.reload.spendable_coins

    get admin_audit_log_path
    assert_select ".audit-row", text: /Refunded an order.*Lost in the post\./m
  end

  test "a fulfiller reopens an order marked fulfilled by mistake" do
    buyer = create_veteran
    order = order!(buyer, status: :fulfilled, fulfilled_by: @admin, fulfilled_at: Time.current,
                          external_note: "Tracking number 1Z999.")
    sign_in_as @admin

    post reopen_fulfilment_order_path(order), params: { reason: "" }
    assert order.reload.fulfilled?

    post reopen_fulfilment_order_path(order), params: { reason: "Clicked the wrong order; nothing shipped." }
    order.reload
    assert order.approved?
    assert_nil order.fulfilled_at
    assert_nil order.fulfilled_by
    assert_nil order.external_note
    assert_equal @admin, order.approved_by

    with_airtable do
      table = ERB::Util.url_encode(Airtable::Schema.transactions_table)
      upsert = stub_request(:patch, airtable_url("/v0/appTest/#{table}")).with do |request|
        fields = JSON.parse(request.body).dig("records", 0, "fields")
        fields.key?("Fulfilled At") && fields["Fulfilled At"].nil?
      end.to_return(status: 200, body: { records: [] }.to_json, headers: { "Content-Type" => "application/json" })
      perform_enqueued_jobs(only: ShopTransactionJob)
      assert_requested upsert
    end

    get fulfilment_order_path(order)
    assert_select "form[action=?]", fulfil_fulfilment_order_path(order)

    get admin_audit_log_path
    assert_select ".audit-row", text: /Reopened an order.*nothing shipped/m

    sign_in_as buyer
    post reopen_fulfilment_order_path(order), params: { reason: "Please." }
    assert_response :not_found
  end

  test "reopening a fulfilled order of a suspended buyer holds it until the suspension lifts" do
    buyer = create_veteran
    order = order!(buyer, status: :fulfilled, fulfilled_by: @admin, fulfilled_at: Time.current)
    buyer.update_columns(suspended_at: Time.current)
    sign_in_as @admin

    post reopen_fulfilment_order_path(order), params: { reason: "Nothing shipped." }
    order.reload
    assert order.on_hold?
    assert_equal User::SUSPENDED_HOLD_REASON, order.hold_reason

    post unsuspend_admin_user_path(buyer)
    assert order.reload.approved?
  end

  test "lifting a suspension releases the orders it held and sends one message" do
    buyer = create_veteran
    waiting = order!(buyer, status: :placed)
    approved = order!(buyer, status: :approved, approved_by: @admin, approved_at: 1.day.ago)
    integrity = order!(buyer, status: :on_hold, hold_reason: ShopOrder::FAILED_INTEGRITY)
    by_hand = order!(buyer, status: :on_hold, held_by: @admin, hold_reason: "Checking the address.")
    sign_in_as @admin

    post suspend_admin_user_path(buyer), params: { reason: "Alt account." }
    assert [ waiting, approved ].all? { it.reload.on_hold? }

    sent = dms_from { post unsuspend_admin_user_path(buyer) }

    assert waiting.reload.placed?
    assert approved.reload.approved?
    assert [ integrity, by_hand ].all? { it.reload.on_hold? }
    assert_equal 2, AdminAction.where(actor: @admin, action: "order.released").count
    assert_equal [ "staff" ], sent.map { it[:category] }
    assert_match(/2 shop orders/, sent.sole[:text])
  end

  test "a member still banned by Hackatime keeps their holds until an admin overrides the ban" do
    buyer = create_veteran
    order = order!(buyer, status: :placed)
    sign_in_as @admin
    post suspend_admin_user_path(buyer), params: { reason: "Alt account." }
    buyer.update_columns(hackatime_trust_level: User::HACKATIME_BANNED_LEVEL)

    sent = dms_from { post unsuspend_admin_user_path(buyer) }

    assert order.reload.on_hold?
    assert_equal 1, sent.size
    assert_no_match(/shop order/, sent.sole[:text])

    post override_hackatime_ban_admin_user_path(buyer)
    assert order.reload.placed?
  end

  test "lifting a suspension twice is recorded and announced once" do
    buyer = create_veteran
    sign_in_as @admin
    post suspend_admin_user_path(buyer), params: { reason: "Alt account." }

    sent = dms_from do
      post unsuspend_admin_user_path(buyer)
      post unsuspend_admin_user_path(buyer)
    end

    assert_equal "This account isn't suspended.", flash[:alert]
    assert_equal 1, AdminAction.where(target: buyer, action: "user.unsuspended").count
    assert_equal 1, sent.size
  end

  test "an overlong release or reopen reason is cut short, not crashed on" do
    held = approved_project
    rejected = create_shipped_project
    rejected.reject!(reviewer: create_reviewer, reason: "The demo link is dead.")
    sign_in_as @admin

    post release_admin_project_path(held), params: { reason: "x" * 6_000 }
    assert_redirected_to admin_project_path(held)
    assert held.reload.released_at
    assert_equal 1_000, held.events.internal.last.body.count("x")

    post reopen_admin_project_path(rejected), params: { reason: "y" * 6_000 }
    assert_redirected_to admin_project_path(rejected)
    assert rejected.reload.submitted?
    follow_redirect!
    save_body("overlong-reason")
  end

  test "reopening a rejected reship after the round before it was reverted widens its hour window" do
    project = approved_project(integrity: :passed)
    first_window = project.current_ship_snapshot.window_start_at
    project.ship!(actor: project.user)
    project.reload.reject!(reviewer: create_reviewer, reason: "The demo link is dead.")
    project.reload.revert!(actor: @admin, reason: "Copied from a tutorial.")
    reship = project.reload.current_ship_snapshot
    assert_not_equal first_window, reship.window_start_at
    sign_in_as @admin

    assert_enqueued_with(job: ShipSnapshotFetchJob, args: [ reship.id ]) do
      post reopen_admin_project_path(project), params: { reason: "The rejection was a mistake." }
    end

    reship.reload
    assert reship.pending?
    assert_equal first_window, reship.window_start_at
    assert_nil reship.fetched_at
    follow_redirect!
    save_body("reopen-widened-window")
  end
end
