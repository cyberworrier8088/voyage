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
    drop_expired_events

    # Suspended users who were already sent stay in the sweep, so their row is cleared rather than left stale.
    current = User.where(onboarding_step: :done).or(User.where(created_at: Airtable::UserRow::LOOK_BACK.ago..))
    users = User.where(suspended_at: nil).merge(current).or(User.where.not(airtable_digest: nil))
    users = users.where(id: user_ids) if user_ids
    slices = users.find_in_batches.flat_map { |batch| pending_in(batch).last.map { |user, *| user.id } }
                  .each_slice(Airtable::Client::BATCH_SIZE).to_a

    slices.each_with_index do |ids, index|
      sent += push(client, ids)
      sleep PAUSE_BETWEEN_BATCHES unless index == slices.length - 1
    end

    Rails.logger.info("[airtable] synced #{sent} #{'user'.pluralize(sent)}")
    sent
  end

  private

  def drop_expired_events
    dropped = LoopsEvent.expired.delete_all
    Rails.logger.warn("[loops] dropped #{dropped} #{'event'.pluralize(dropped)} that waited too long") if dropped.positive?
  end

  def pending_in(users)
    lookup = Airtable::UserRow::Lookup.new(users)
    [ lookup, users.filter_map { |user| pending(user, lookup) } ]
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

  # The rows are built again here, so a sweep that outlasts the concurrency limit can't push a row read before
  # a newer push. Digest stamped only after the write succeeds, so a failed batch retries next run.
  def push(client, ids)
    lookup, batch = pending_in(User.where(id: ids).order(:id).to_a)
    return 0 if batch.empty?

    client.upsert(table: Airtable::Schema.users_table,
                  records: batch.map(&:last),
                  merge_on: Airtable::Schema::USER_KEY)

    batch.each { |user, digest, _fields| stamp(user, digest, lookup) }
    batch.length
  rescue Airtable::Client::RateLimited
    raise
  rescue Airtable::Client::Error => e
    Rails.logger.warn("[airtable] batch of #{ids.length} failed: #{e.message}")
    0
  end

  def stamp(user, digest, lookup)
    sent = lookup.events(user).reject(&:pushed_at)

    User.transaction do
      user.update_columns(airtable_digest: digest, airtable_synced_at: Time.current)
      LoopsEvent.mark_pushed(sent)
    end

    behind = sent.any? && LoopsEvent.waiting.exists?(user_id: user.id, key: sent.map(&:key))
    self.class.set(wait: LoopsEvent::GAP).perform_later(user_ids: [ user.id ]) if behind
  end
end
