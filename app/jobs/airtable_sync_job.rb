# frozen_string_literal: true

# The only writer to the users table. A run is the half-hourly sweep, or one member's row right after an email
# event. One run at a time, so a sweep that read a row before an event can't overwrite the newer push.
class AirtableSyncJob < ApplicationJob
  queue_as :default
  limits_concurrency to: 1, key: "airtable_users", duration: 15.minutes
  # A push enqueued inside the event's transaction would otherwise read the row before the event exists.
  self.enqueue_after_transaction_commit = true

  PAUSE_BETWEEN_BATCHES = 0.25

  MAX_RATE_LIMIT_RETRIES = 5

  rescue_from Airtable::Client::RateLimited do |error|
    if executions < MAX_RATE_LIMIT_RETRIES
      Rails.logger.warn("[airtable] rate limited, retrying in #{error.retry_after}s")
      retry_job wait: error.retry_after.seconds
    else
      Sentry.capture_exception(error, extra: { tries: MAX_RATE_LIMIT_RETRIES })
    end
  end

  discard_on Airtable::Client::NotConfigured do |_job, error|
    Rails.logger.info("[airtable] not configured, skipped the sweep: #{error.message}")
  end

  def perform(user_ids: nil)
    return unless Airtable::Client.configured?

    client = Airtable::Client.new
    sent = 0

    # Suspended users who were already sent stay in the sweep, so their row is cleared rather than left stale.
    current = User.where(onboarding_step: :done).or(User.where(created_at: Airtable::UserRow::LOOK_BACK.ago..))
    users = User.where(suspended_at: nil).merge(current).or(User.where.not(airtable_digest: nil))
    users = users.where(id: user_ids) if user_ids
    batches = users.find_in_batches.flat_map { |batch| pending_in(batch) }
                  .each_slice(Airtable::Client::BATCH_SIZE).to_a

    batches.each_with_index do |batch, index|
      sent += push(client, batch)
      sleep PAUSE_BETWEEN_BATCHES unless index == batches.length - 1
    end

    Rails.logger.info("[airtable] synced #{sent} #{'user'.pluralize(sent)}")
    sent
  end

  private

  def pending_in(users)
    lookup = Airtable::UserRow::Lookup.new(users)
    users.filter_map { |user| pending(user, lookup) }
  end

  def pending(user, lookup)
    fields = Airtable::UserRow.for(user, lookup)
    digest = Airtable::UserRow.digest(fields)
    return nil if digest == user.airtable_digest

    [ user, digest, fields ]
  rescue StandardError => e
    Sentry.capture_exception(e, extra: { user_id: user.id })
    nil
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
