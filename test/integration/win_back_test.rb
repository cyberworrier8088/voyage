# frozen_string_literal: true

require "test_helper"

class WinBackTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  SATURDAY_AFTERNOON = Time.utc(2026, 10, 10, 16)

  setup do
    Rails.application.config.airtable.pat = "pat-test"
    Rails.application.config.airtable.base_id = "appTest"
  end

  teardown do
    Rails.application.config.airtable.pat = nil
    Rails.application.config.airtable.base_id = nil
  end

  test "the sweep stamps each state, messages once, clears on leaving, and syncs the stamps to Airtable" do
    travel_to(SATURDAY_AFTERNOON)

    lapsed = travel_to(10.days.ago) { linked(name: "Quirrel").tap { |user| create_project(user: user) } }
    active = travel_to(10.days.ago) { linked(name: "Elderbug").tap { |user| create_project(user: user) } }
    VisitDay.record!(active)
    VisitDay.record!(lapsed, on: 10.days.ago.to_date)
    long_gone = travel_to(90.days.ago) { linked.tap { |user| create_project(user: user) } }
    VisitDay.record!(long_gone, on: 90.days.ago.to_date)
    old_rich = travel_to(90.days.ago) { create_veteran(hackatime_access_token: "tok", hackatime_token_expires_at: nil) }
    unlinked = travel_to(5.days.ago) { create_user(name: "Zote") }
    expired = travel_to(20.days.ago) { linked(name: "Myla", hackatime_token_expires_at: 10.days.from_now) }
    long_expired = travel_to(60.days.ago) { linked(hackatime_token_expires_at: 20.days.from_now) }
    short, done = 2.times.map { |i| linked(name: "Hornet #{i}") }
    circuit = create_circuit(short, done)
    circuit.current_week!.members.find_by!(user: done).update!(logged_at: Time.current)
    rich = travel_to(20.days.ago) { create_veteran(name: "Sly", hackatime_access_token: "tok", hackatime_token_expires_at: nil) }
    travel_to(10.days.ago) { create_project(user: rich) }
    VisitDay.record!(rich, on: 10.days.ago.to_date)
    ShopItem.create!(name: "Lumafly lantern").shop_item_regions.create!(region: :usa, hours: 1)

    assert_equal [ lapsed.id, rich.id, short.id, expired.id ].sort, reminders_from { WinBackSweepJob.perform_now }.sort

    assert_equal [ lapsed.id, rich.id ].sort, marked("lapsed_with_draft")
    assert_equal [ unlinked.id ], marked("hackatime_unlinked")
    assert_equal [ expired.id ], marked("hackatime_expired")
    assert_empty WinBackMark.where(user: long_expired)
    assert_equal [ short.id ], marked("circuit_short_hours")
    assert_equal [ rich.id ], marked("coins_unspent")
    assert_empty WinBackMark.where(user: [ long_gone, old_rich ]).where.not(key: "hackatime_unlinked")
    first_stamp = WinBackMark.find_by!(user: lapsed).marked_at

    travel 1.hour
    assert_empty reminders_from { WinBackSweepJob.perform_now }
    assert_equal first_stamp, WinBackMark.find_by!(user: lapsed).marked_at

    VisitDay.record!(lapsed)
    WinBackSweepJob.perform_now
    assert_empty marked("lapsed_with_draft") & [ lapsed.id ]

    upserts = []
    stub_request(:any, airtable_records_url(Airtable::Schema.users_table))
      .to_return { |request| upserts << JSON.parse(request.body); { status: 200, body: { records: [] }.to_json, headers: { "Content-Type" => "application/json" } } }
    AirtableSyncJob.perform_now

    rows = upserts.flat_map { |body| body["records"] }.map { |record| record["fields"] }.index_by { |f| f["User ID"] }
    assert_nil rows[lapsed.id.to_s]["Loops - voyageLapsedWithDraft"]
    assert_equal WinBackMark.find_by!(user: unlinked).marked_at.utc.iso8601, rows[unlinked.id.to_s]["Loops - voyageHackatimeUnlinked"]
    assert_not_nil rows[expired.id.to_s]["Loops - voyageHackatimeExpired"]
    assert_nil rows[expired.id.to_s]["Loops - voyageHackatimeUnlinked"]
    assert_not_nil rows[short.id.to_s]["Loops - voyageCircuitShortHours"]
    assert_not_nil rows[rich.id.to_s]["Loops - voyageCoinsUnspent"]
    assert_nil rows[active.id.to_s]["Loops - voyageLapsedWithDraft"]
    [ lapsed, active, unlinked, short, rich ].each do |member|
      assert_equal Airtable::UserRow.for(member.reload), rows[member.id.to_s]
      assert_equal Airtable::UserRow.digest(rows[member.id.to_s]), member.airtable_digest
    end

    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/win_back_airtable.json"), JSON.pretty_generate(upserts))
  end

  test "someone in two states at once gets one Slack message, and nothing more inside a week" do
    travel_to(SATURDAY_AFTERNOON)
    rich = travel_to(20.days.ago) { create_veteran(hackatime_access_token: "tok", hackatime_token_expires_at: nil) }
    travel_to(10.days.ago) { create_project(user: rich) }
    VisitDay.record!(rich, on: 10.days.ago.to_date)
    ShopItem.create!(name: "Lumafly lantern").shop_item_regions.create!(region: :usa, hours: 1)

    assert_equal [ rich.id ], reminders_from { WinBackSweepJob.perform_now }

    WinBackMark.where(user: rich).delete_all
    travel 3.days
    assert_empty reminders_from { WinBackSweepJob.perform_now }
    assert_equal 2, WinBackMark.where(user: rich).count
  end

  private

  def linked(**attrs) = create_user(hackatime_access_token: "tok", hackatime_token_expires_at: nil, **attrs)

  def marked(key) = WinBackMark.where(key: key).pluck(:user_id).sort

  def reminders_from
    already = enqueued_jobs.size
    yield
    enqueued_jobs.drop(already)
                 .select { |job| job["job_class"] == "SlackDmJob" && job["arguments"].first["category"] == "reminder" }
                 .map { |job| job["arguments"].first["user_id"] }
  end
end
