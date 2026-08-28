# frozen_string_literal: true

# Pushes every user row Airtable doesn't already have. Nothing schedules this
# yet — intended cadence is half-hourly
# (`*/30 * * * * bin/rails runner AirtableSyncJob.perform_now`). Idempotent,
# safe to run from console/cron/scheduler and safe to run twice. This sweep is
# the only writer, rather than enqueuing per change, to keep ordering and rate
# limiting in one place.
class AirtableSyncJob < ApplicationJob
  queue_as :default

  # Airtable allows 5 req/s per base; batches of 10 with this pause stay under it.
  PAUSE_BETWEEN_BATCHES = 0.25

  MAX_RATE_LIMIT_RETRIES = 5

  rescue_from Airtable::Client::RateLimited do |error|
    if executions < MAX_RATE_LIMIT_RETRIES
      Rails.logger.warn("[airtable] rate limited, retrying in #{error.retry_after}s")
      retry_job wait: error.retry_after.seconds
    else
      ErrorReport.record(source: self.class.name, error: error,
                         message: "sweep still rate limited after #{MAX_RATE_LIMIT_RETRIES} tries")
    end
  end

  discard_on Airtable::Client::NotConfigured do |_job, error|
    Rails.logger.info("[airtable] not configured, skipped the sweep: #{error.message}")
  end

  def perform
    return unless Airtable::Client.configured?

    client = Airtable::Client.new
    sent = 0

    batches = User.find_each.filter_map { |user| pending(user) }
                  .each_slice(Airtable::Client::BATCH_SIZE).to_a

    batches.each_with_index do |batch, index|
      sent += push(client, batch)
      sleep PAUSE_BETWEEN_BATCHES unless index == batches.length - 1
    end

    Rails.logger.info("[airtable] synced #{sent} #{'user'.pluralize(sent)}")
    sent
  end

  private

  # Nil when the row already matches, so the sweep only writes what changed.
  def pending(user)
    digest = Airtable::UserRow.digest_for(user)
    return nil if digest == user.airtable_digest

    [ user, digest, Airtable::UserRow.for(user) ]
  end

  # Digest stamped only after the write succeeds, so a failed batch retries next run.
  def push(client, batch)
    client.upsert(table: Airtable::Schema.users_table,
                  records: batch.map(&:last),
                  merge_on: Airtable::Schema::USER_KEY)

    batch.each do |user, digest, _fields|
      user.update_columns(airtable_digest: digest, airtable_synced_at: Time.current)
    end

    batch.length
  rescue Airtable::Client::RateLimited
    raise
  rescue Airtable::Client::Error => e
    Rails.logger.warn("[airtable] batch of #{batch.length} failed: #{e.message}")
    0
  end
end
