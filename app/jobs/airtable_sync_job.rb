# frozen_string_literal: true

# The walk past everybody, pushing whatever Airtable does not already have.
#
# Nothing schedules this yet: there is no recurring adapter in this repo, so it
# runs when something runs it. Written as one idempotent pass, so a console
# call, a host cron or a scheduler are all safe, and safe twice. Half-hourly is
# the intended cadence (`*/30 * * * * bin/rails runner AirtableSyncJob.perform_now`).
#
# The sweep is the only writer. Enqueuing on every change instead would put the
# ordering and the rate limit in as many places as there are acts.
class AirtableSyncJob < ApplicationJob
  queue_as :default

  # Airtable allows five requests a second per base. One batch of ten users per
  # request with a pause between them stays well under it without needing to
  # measure anything.
  PAUSE_BETWEEN_BATCHES = 0.25

  # Capped like every other retry in the app: a persistent 429 means the sweep
  # gives up and reports rather than restarting the whole walk forever.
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
      # Between batches and not after the last one, so a sweep with nothing
      # left to do ends rather than waits.
      sleep PAUSE_BETWEEN_BATCHES unless index == batches.length - 1
    end

    Rails.logger.info("[airtable] synced #{sent} #{'user'.pluralize(sent)}")
    sent
  end

  private

  # Nil for anybody whose row over there already matches, which is what keeps a
  # half-hourly sweep from being a full rewrite of the base every half hour.
  def pending(user)
    digest = Airtable::UserRow.digest_for(user)
    return nil if digest == user.airtable_digest

    [ user, digest, Airtable::UserRow.for(user) ]
  end

  # Per batch, so one bad row does not cost the rest of the sweep. The digest
  # is stamped only after Airtable has taken the write, so a failure means the
  # next run tries again rather than believing it succeeded.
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
