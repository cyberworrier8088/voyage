# frozen_string_literal: true

require "test_helper"

class OrderMessagesTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  SAVED = Rails.root.join("tmp/screenshots/order-messages")

  setup do
    @item = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun, stock: 5)
    @item.shop_item_regions.create!(region: :usa, hours: 1)
    @buyer = create_veteran(name: "Hornet", address_line_1: "1 Crossroads Way", country: "US",
                            verification_status: "verified")
    @fulfiller = create_user(admin: true, name: "Iselda")
  end

  def order_for(buyer = @buyer, status: :placed)
    ShopOrder.create!(user: buyer, shop_item: @item, item_name: @item.name, quantity: 1, status: status,
                      region: "usa", unit_coins: 0, total_coins: 0, unit_gems: 0, total_gems: 0)
  end

  def shop_messages_from
    already = enqueued_jobs.size
    yield
    enqueued_jobs.drop(already)
                 .select { |job| job["job_class"] == "SlackDmJob" }
                 .map { |job| job["arguments"].first.symbolize_keys }
                 .select { |message| message[:category] == "shop" }
  end

  def save(name, text)
    FileUtils.mkdir_p(SAVED)
    File.write(SAVED.join("#{name}.txt"), text)
  end

  def bells(order) = Notification.where(user: order.user, subject: order).order(:id).pluck(:title)

  test "a buyer's note can't inject Slack links or mentions into the order message" do
    sign_in_as @buyer

    placed = shop_messages_from do
      post shop_orders_path, params: { item_id: @item.id, region: "usa", quantity: 1,
                                       user_note: "<!channel> see <https://x.example|here> & thanks" }
    end.sole
    save("placed-with-note", placed[:text])

    assert_includes placed[:text], "&lt;!channel&gt; see &lt;https://x.example|here&gt; &amp; thanks"
  end

  test "one order sends a message at each state change a staff member makes" do
    order = order_for
    sign_in_as @fulfiller

    held = shop_messages_from do
      post hold_fulfilment_order_path(order), params: { reason: "Address looks like a reshipper." }
    end.sole
    save("1-held", held[:text])
    assert order.reload.on_hold?
    assert_includes held[:text], "Order ##{order.id}"
    assert_includes held[:text], "Pocket Lantern"
    assert_no_match(/reshipper/, held[:text])

    released = shop_messages_from { post release_fulfilment_order_path(order) }.sole
    save("2-released", released[:text])
    assert order.reload.placed?
    assert_includes released[:text], "Order ##{order.id}"

    approved = shop_messages_from { post approve_fulfilment_order_path(order) }.sole
    save("3-approved", approved[:text])
    assert order.reload.approved?
    assert_includes approved[:text], "Order ##{order.id}"

    refunded = shop_messages_from do
      post refund_fulfilment_order_path(order), params: { shop_order: { external_note: "Wrong region <US>." } }
    end.sole
    save("4-refunded", refunded[:text])
    assert order.reload.refunded?
    assert_includes refunded[:text], "Wrong region &lt;US&gt;."

    assert_equal 4, bells(order).size
    assert_empty bells(order).grep(/reshipper/)
  end

  test "an order released while the buyer is unverified says it waits on identity" do
    buyer = create_veteran(ysws_eligible: false, verification_status: "pending")
    order = order_for(buyer, status: :on_hold)
    sign_in_as @fulfiller

    released = shop_messages_from { post release_fulfilment_order_path(order) }.sole
    save("released-unverified", released[:text])

    assert order.reload.awaiting_verification?
    assert_match(/Hack Club Auth/, released[:text])
  end

  test "a cleared identity check tells the buyer the order is in the queue" do
    buyer = create_veteran(ysws_eligible: false, verification_status: "pending")
    order = order_for(buyer, status: :awaiting_verification)

    cleared = shop_messages_from { buyer.apply_verification!(status: "verified", eligible: true) }.sole
    save("verification-cleared", cleared[:text])

    assert order.reload.placed?
    assert_includes cleared[:text], "Order ##{order.id}"
    assert_equal 1, bells(order).size
  end

  test "an automatic hold sends a message and an automatic approval does not" do
    order = order_for

    @buyer.update_columns(verification_status: "ineligible")
    held = shop_messages_from { @buyer.settle_waiting_orders! }.sole
    save("held-automatically", held[:text])
    assert order.reload.on_hold?
    assert_no_match(/ineligible/i, held[:text])

    quiet = order_for(create_veteran(verification_status: "verified"))
    assert_empty shop_messages_from { quiet.approve!(actor: nil) }
    assert quiet.reload.approved?
  end

  test "a refund keeps the staff-only reason away from the buyer" do
    order = order_for
    sign_in_as @fulfiller

    refunded = shop_messages_from do
      post refund_fulfilment_order_path(order),
           params: { shop_order: { external_note: "This item is out of stock." },
                     internal_reason: "Supplier dropped us, see the vendor thread." }
    end.sole
    assert order.reload.refunded?
    assert_equal "This item is out of stock.", order.external_note
    assert_equal "Supplier dropped us, see the vendor thread.", order.refund_internal_reason
    assert_no_match(/Supplier/, refunded[:text])
    assert_empty Notification.where(user: @buyer).pluck(:title, :body).flatten.compact.grep(/Supplier/)

    get fulfilment_order_path(order)
    assert_select "dd", text: /Supplier dropped us/
    save("refund-staff-page.html", response.body)

    sign_in_as @buyer
    get shop_order_path(order)
    follow_redirect!
    assert_response :success
    assert_includes response.body, "This item is out of stock."
    assert_no_match(/Supplier/, response.body)
  end

  test "a refund without a staff-only reason still goes through" do
    order = order_for
    sign_in_as @fulfiller

    post refund_fulfilment_order_path(order), params: { shop_order: { external_note: "Wrong region." } }

    assert order.reload.refunded?
    assert_nil order.refund_internal_reason
    get fulfilment_order_path(order)
    assert_select "form#refund_form textarea[name=internal_reason]", count: 0
  end

  test "an open order's refund form has a staff-only reason box" do
    order = order_for
    sign_in_as @fulfiller

    get fulfilment_order_path(order)

    assert_select "form#refund_form textarea[name=internal_reason]:not([required])"
    assert_select "form#refund_form textarea[name=?][required]", "shop_order[external_note]"
  end

  test "a refund or a rejection without a reason is refused on the server" do
    order = order_for
    sign_in_as @fulfiller

    post refund_fulfilment_order_path(order), params: { shop_order: { external_note: "  " } }
    assert order.reload.placed?
    assert flash[:alert].present?

    post reject_fulfilment_order_path(order), params: { shop_order: { external_note: "  " } }
    assert order.reload.placed?
    assert flash[:alert].present?

    get fulfilment_order_path(order)
    assert_select "form[action=?] textarea[required]", refund_fulfilment_order_path(order)
  end

  test "the buyer's order page says what each waiting state needs" do
    buyer = create_veteran(ysws_eligible: false, verification_status: "pending")
    waiting = order_for(buyer, status: :awaiting_verification)
    held = order_for(buyer, status: :on_hold)
    refunded = order_for(buyer)
    refunded.refund!(actor: @fulfiller, note: "Wrong region.")
    sign_in_as buyer

    get inventory_path
    File.write(SAVED.tap { |dir| FileUtils.mkdir_p(dir) }.join("inventory.html"), response.body)

    assert_select "##{dom_id(waiting)} a[href=?]", Rails.application.config.hack_club_auth.base_url
    assert_select "##{dom_id(held)} .order-progress", text: /don't need to do anything/
    assert_select "##{dom_id(refunded)} blockquote", text: /Wrong region\./
  end
end
