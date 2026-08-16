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

  test "sends a user who has never been synced" do
    user = create_user
    stub_airtable(users_url, { records: [] })

    assert_equal 1, AirtableSyncJob.perform_now

    assert_requested(:patch, users_url) do |request|
      JSON.parse(request.body)["records"].first["fields"]["User ID"] == user.id.to_s
    end
  end

  test "stamps the digest so the next sweep sends nothing" do
    user = create_user
    stub_airtable(users_url, { records: [] })

    AirtableSyncJob.perform_now
    user.reload

    assert_equal Airtable::UserRow.digest_for(user), user.airtable_digest
    assert_not_nil user.airtable_synced_at

    # Still one request in total: the second sweep found nothing to say.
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

  test "batches at the size one write takes" do
    12.times { create_user }
    stub = stub_airtable(users_url, { records: [] })

    assert_equal 12, AirtableSyncJob.perform_now

    assert_requested stub, times: 2
  end

  # The digest is only stamped after Airtable has taken the write, so a failure
  # means the next run tries again rather than believing it succeeded.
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
