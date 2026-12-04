# frozen_string_literal: true

require "test_helper"

class LoopsEventsTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    Rails.application.config.airtable.pat = "pat-test"
    Rails.application.config.airtable.base_id = "appTest"
    @item = ShopItem.create!(name: "Lumafly lantern", status: :hidden)
  end

  teardown do
    Rails.application.config.airtable.pat = nil
    Rails.application.config.airtable.base_id = nil
  end

  def col(property) = Airtable::Schema.loops_column(property)

  test "each email event reaches Airtable as its own Loops timestamp, ID and name, right after it happens" do
    member = create_veteran(name: "Quirrel")
    project = create_shipped_project(user: member, title: "Tide Clock")
    order = place_order(member)

    pushes = pushed_rows do
      Notices.verdict(project, verdict: :approved, reason: "Lovely README.", coins: 80)
      Notices.order_fulfilled(order)
    end

    assert_equal 2, pushes.length, "each event pushes the member's row without waiting for the sweep"
    row = pushes.last.fetch(member.id.to_s)
    assert_not_nil row[col("voyageProjectApproved")]
    assert_equal project.id.to_s, row[col("voyageApprovedProjectId")]
    assert_equal "Tide Clock", row[col("voyageApprovedProjectTitle")]
    assert_not_nil row[col("voyageOrderShipped")]
    assert_equal order.id.to_s, row[col("voyageShippedOrderId")]
    assert_equal "Lumafly lantern", row[col("voyageShippedItem")]
    assert_nil row[col("voyageProjectRejected")]

    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/loops_events_airtable.json"), JSON.pretty_generate(row))
  end

  test "a member who muted these DMs still gets the email, and on hold and rejected share one email" do
    muted = create_veteran(name: "Zote", muted_notices: %w[shop])
    held = place_order(muted)
    rejected = place_order(muted)

    row = pushed_rows do
      Notices.order_held(held)
      travel 1.minute
      Notices.order_rejected(rejected)
    end.last.fetch(muted.id.to_s)

    assert_not_nil row[col("voyageOrderProblem")]
    assert_equal rejected.id.to_s, row[col("voyageProblemOrderId")]
  end

  test "coins removed says why, and sends nothing when no coins were removed" do
    member = create_veteran(name: "Hornet")
    project = create_shipped_project(user: member, title: "Weather Bot")

    row = pushed_rows { Notices.integrity_failed(project, coins: 0) }.last&.fetch(member.id.to_s)
    assert_nil row&.dig(col("voyageCoinsRemoved"))

    row = pushed_rows { Notices.integrity_failed(project, coins: 120, orders_held: 1) }.last.fetch(member.id.to_s)
    assert_equal "Weather Bot failed an integrity check and needs another review. " \
                 "Your open shop orders are on hold until then.", row[col("voyageCoinsRemovedReason")]

    row = pushed_rows { Notices.reverted(project, reason: "Idle editor time.", coins: 120) }.last.fetch(member.id.to_s)
    assert_equal "Staff reversed the approval of Weather Bot: Idle editor time.", row[col("voyageCoinsRemovedReason")]
  end

  test "a circuit invitation emails the invitee with the circuit and who invited them" do
    inviter = create_veteran(name: "Hornet")
    invitee = create_veteran(name: "Quirrel")
    circuit = create_circuit(inviter, name: "Night Owls")

    row = pushed_rows { CircuitInvitation.invite!(circuit: circuit, inviter: inviter, invitee: invitee) }
          .last.fetch(invitee.id.to_s)

    assert_not_nil row[col("voyageCircuitInvited")]
    assert_equal circuit.id.to_s, row[col("voyageInvitedCircuitId")]
    assert_equal "Night Owls", row[col("voyageInvitedCircuitName")]
    assert_equal inviter.display_name, row[col("voyageCircuitInviter")]
  end

  test "suspension clears every email timestamp so no workflow matches" do
    member = create_veteran(name: "Myla")
    pushed_rows { Notices.order_placed(place_order(member)) }

    member.update!(suspended_at: Time.current)
    assert_nil Airtable::UserRow.for(member.reload)[col("voyageOrderPlaced")]
  end

  private

  def place_order(user)
    ShopOrder.create!(user: user, shop_item: @item, item_name: @item.name, quantity: 1, status: :placed,
                      region: "usa", unit_coins: 10, total_coins: 10, unit_gems: 0, total_gems: 0)
  end

  # Runs the pushes the block enqueued and returns each push's rows by user id.
  def pushed_rows(&)
    pushes = []
    stub_request(:any, airtable_records_url(Airtable::Schema.users_table)).to_return do |request|
      pushes << JSON.parse(request.body)["records"].to_h { |record| [ record["fields"]["User ID"], record["fields"] ] }
      { status: 200, body: { records: [] }.to_json, headers: { "Content-Type" => "application/json" } }
    end
    perform_enqueued_jobs(only: AirtableSyncJob, &)
    pushes
  end
end
