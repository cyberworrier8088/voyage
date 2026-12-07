# frozen_string_literal: true

class RsvpSyncJob < ApplicationJob
  queue_as :default

  discard_on ActiveRecord::RecordNotFound

  retry_on Airtable::Client::Error, wait: :polynomially_longer, attempts: 5 do |job, error|
    Sentry.capture_exception(error, extra: { rsvp_id: job.arguments.first })
  end

  discard_on Airtable::Client::NotConfigured do |_job, error|
    Rails.logger.info("[airtable] rsvps not configured, skipped: #{error.message}")
  end

  def perform(rsvp_id)
    rsvp = Rsvp.find(rsvp_id)
    return unless Airtable::Client.configured?

    at = rsvp.created_at.utc.iso8601
    Airtable::Client.new.upsert(table: Airtable::Schema.rsvps_table,
                                records: [ { Airtable::Schema::RSVP_KEY => rsvp.email, "RSVPed At" => at,
                                             Airtable::Schema.loops_column(Airtable::Schema::SIGN_UP_PROPERTY) => at,
                                             Airtable::Schema.loops_column(Airtable::Schema::FIRST_NAME_PROPERTY) =>
                                               Airtable::UserRow::NAME_FALLBACK } ],
                                merge_on: Airtable::Schema::RSVP_KEY)
  end
end
