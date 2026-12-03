# frozen_string_literal: true

require "test_helper"

class LoopsEventsTest < ActionDispatch::IntegrationTest
  setup do
    Rails.application.config.airtable.pat = "pat-test"
    Rails.application.config.airtable.base_id = "appTest"
    @item = ShopItem.create!(name: "Lumafly lantern", status: :hidden)
  end

  teardown do
    Rails.application.config.airtable.pat = nil
    Rails.application.config.airtable.base_id = nil
  end

  test "member events reach Airtable as a Loops timestamp plus the values the email shows" do
    member = create_veteran(name: "Quirrel")
    muted = create_veteran(name: "Zote", muted_notices: %w[verdict shop])
    project = create_shipped_project(user: member, title: "Tide Clock")
    other = create_shipped_project(user: muted, title: "Pale Map")

    Notices.verdict(project, verdict: :approved, reason: "Lovely README.", coins: 80)
    Notices.verdict(other, verdict: :rejected, reason: "")
    order = place_order(member, external_note: "USPS 9400 1000")
    Notices.order_fulfilled(order)
    Notices.order_held(place_order(muted))

    rows = synced_rows
    row = rows.fetch(member.id.to_s)
    assert_not_nil row["Loops - voyageProjectApproved"]
    assert_equal "Tide Clock", row["Review Project Title"]
    assert_equal project.id, row["Review Project ID"]
    assert_equal order.id, row["Order ID"]
    assert_equal 80, row["Review Coins"]
    assert_equal "Lovely README.", row["Review Note"]
    assert_match %r{/projects/#{project.to_param}\z}, row["Review Project URL"]
    assert_not_nil row["Loops - voyageOrderShipped"]
    assert_equal "Lumafly lantern", row["Order Item Name"]
    assert_equal "USPS 9400 1000", row["Order Note"]
    assert_match %r{\Ahttps?://}, row["Order Item Image URL"]
    assert_nil row["Loops - voyageProjectRejected"]

    muted_row = rows.fetch(muted.id.to_s)
    assert_not_nil muted_row["Loops - voyageProjectRejected"], "a member who muted these DMs still gets the email"
    assert_equal LoopsEvent::NOTE_FALLBACK, muted_row["Review Note"]
    assert_not_nil muted_row["Loops - voyageOrderOnHold"]
    assert_equal LoopsEvent::NOTE_FALLBACK, muted_row["Order Note"], "the hold reason is staff-only"

    travel 1.hour
    Notices.verdict(project, verdict: :rejected, reason: "The demo link is down.")
    again = synced_rows.fetch(member.id.to_s)
    assert_operator again["Loops - voyageProjectRejected"], :>, row["Loops - voyageProjectApproved"]
    assert_equal "The demo link is down.", again["Review Note"]
    assert_equal row["Loops - voyageProjectApproved"], again["Loops - voyageProjectApproved"]

    member.update!(suspended_at: Time.current)
    assert_nil Airtable::UserRow.for(member.reload)["Loops - voyageProjectRejected"]

    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/loops_events_airtable.json"), JSON.pretty_generate(rows))
  end

  private

  def place_order(user, **attrs)
    ShopOrder.create!({ user: user, shop_item: @item, item_name: @item.name, quantity: 1, status: :placed,
                        region: "usa", unit_coins: 10, total_coins: 10, unit_gems: 0, total_gems: 0 }.merge(attrs))
  end

  def synced_rows
    upserts = []
    stub_request(:any, airtable_records_url(Airtable::Schema.users_table)).to_return do |request|
      upserts << JSON.parse(request.body)
      { status: 200, body: { records: [] }.to_json, headers: { "Content-Type" => "application/json" } }
    end
    AirtableSyncJob.perform_now
    upserts.flat_map { |body| body["records"] }.map { |record| record["fields"] }.index_by { |f| f["User ID"] }
  end
end
