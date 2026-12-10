# frozen_string_literal: true

require "test_helper"

class AirtableSyncJobTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    Rails.application.config.airtable.pat = "pat-test"
    Rails.application.config.airtable.base_id = "appTest"
  end

  teardown do
    Rails.application.config.airtable.pat = nil
    Rails.application.config.airtable.base_id = nil
  end

  def users_url = airtable_records_url(Airtable::Schema.users_table)

  test "does nothing at all without a token" do
    Rails.application.config.airtable.pat = nil
    create_user
    stub = stub_airtable(users_url, { records: [] })

    AirtableSyncJob.perform_now

    assert_not_requested stub
  end

  test "one user whose row can't be built doesn't stop the others syncing" do
    broken = create_user
    fine = create_user
    stub_airtable(users_url, { records: [] })

    original = Airtable::UserRow.method(:for)
    Airtable::UserRow.define_singleton_method(:for) do |user, *rest|
      raise NoMethodError, "boom" if user.id == broken.id

      original.call(user, *rest)
    end
    begin
      assert_equal 1, AirtableSyncJob.perform_now
    ensure
      Airtable::UserRow.define_singleton_method(:for, original)
    end

    assert_not_nil fine.reload.airtable_synced_at
    assert_nil broken.reload.airtable_synced_at
  end

  test "a member who hasn't finished onboarding is synced" do
    newcomer = create_user(onboarding_step: :character)
    stub_airtable(users_url, { records: [] })

    assert_equal 1, AirtableSyncJob.perform_now

    assert_requested(:patch, users_url) do |request|
      fields = JSON.parse(request.body)["records"].first["fields"]
      fields["User ID"] == newcomer.id.to_s &&
        fields["#{Airtable::Schema.prefix} - voyageOnboardingUnfinished"] == newcomer.created_at.utc.iso8601
    end
  end

  test "a member who stalled in onboarding before the look-back is never sent" do
    travel_to((Airtable::UserRow::LOOK_BACK + 1.day).ago) { create_user(onboarding_step: :character) }
    stub = stub_airtable(users_url, { records: [] })

    assert_equal 0, AirtableSyncJob.perform_now

    assert_not_requested stub
  end

  test "stamps the digest so the next sweep sends nothing" do
    user = create_user
    stub_airtable(users_url, { records: [] })

    AirtableSyncJob.perform_now
    user.reload

    assert_equal Airtable::UserRow.digest_for(user), user.airtable_digest
    assert_not_nil user.airtable_synced_at

    assert_equal 0, AirtableSyncJob.perform_now
    assert_requested :patch, users_url, times: 1
  end

  test "sends somebody again once their row changes" do
    user = create_user
    stub_airtable(users_url, { records: [] })
    AirtableSyncJob.perform_now

    LedgerEntry.grant!(user: user, kind: :shipped)

    assert_equal 1, AirtableSyncJob.perform_now
  end

  test "a suspended user who was already sent gets their Loops columns cleared" do
    user = create_user
    LedgerEntry.grant!(user: user, kind: :shipped)
    stub = stub_airtable(users_url, { records: [] })
    AirtableSyncJob.perform_now

    user.suspend!
    assert_equal 1, AirtableSyncJob.perform_now

    assert_requested(:patch, users_url) do |request|
      fields = JSON.parse(request.body)["records"].first["fields"]
      triggers = Airtable::Schema.quest_fields + Airtable::Schema.win_back_fields +
                 Airtable::Schema.audience_fields + Airtable::Schema.event_fields
      fields["Suspended At"].present? && triggers.all? { |field| fields.fetch(field[:name]).nil? }
    end
    assert_requested stub, times: 2
  end

  test "a user suspended before their first sync is never sent" do
    create_user(suspended_at: Time.current)
    stub = stub_airtable(users_url, { records: [] })

    assert_equal 0, AirtableSyncJob.perform_now

    assert_not_requested stub
  end

  test "batches at the size one write takes" do
    12.times { create_user }
    stub = stub_airtable(users_url, { records: [] })

    assert_equal 12, AirtableSyncJob.perform_now

    assert_requested stub, times: 2
  end

  test "a row that changes during the sweep is pushed as it is when its batch is sent" do
    users = Array.new(12) { create_user }
    late = users.max_by(&:id)
    requests = []
    stub_request(:patch, users_url).to_return do |request|
      LedgerEntry.grant!(user: late, kind: :devlogged, coins: 2) if requests.empty?
      requests << JSON.parse(request.body)["records"].map { |record| record["fields"] }
      { status: 200, body: { records: [] }.to_json, headers: { "Content-Type" => "application/json" } }
    end

    AirtableSyncJob.perform_now

    row = requests.last.find { |fields| fields["User ID"] == late.id.to_s }
    coins = late.reload.spendable_coins
    assert_operator coins, :>, 0
    assert_equal coins, row[Airtable::Schema.loops_column("voyageCoins")]
    assert_equal 0, AirtableSyncJob.perform_now, "the stamped digest matches the row that was sent"
  end

  test "a failed batch leaves its digests unstamped" do
    user = create_user
    stub_airtable(users_url, { error: { type: "INVALID_REQUEST_UNKNOWN" } }, status: 422)

    assert_equal 0, AirtableSyncJob.perform_now

    assert_nil user.reload.airtable_digest
  end

  test "a rate limit reschedules the sweep rather than dropping it" do
    create_user
    stub_airtable(users_url, {}, status: 429, headers: { "Retry-After" => "17" })

    freeze_time do
      assert_enqueued_with(job: AirtableSyncJob, at: 17.seconds.from_now) do
        AirtableSyncJob.perform_now
      end
    end
  end
end
