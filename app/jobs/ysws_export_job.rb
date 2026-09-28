# frozen_string_literal: true

# Idempotent: the export checks the record id it already stored.
class YswsExportJob < ApplicationJob
  queue_as :default

  discard_on ActiveRecord::RecordNotFound

  # Reported on final failure: nothing on the participant's side reveals a dropped export.
  retry_on Airtable::Client::Error, wait: :polynomially_longer, attempts: 5 do |job, error|
    Sentry.capture_exception(error, extra: { hour_review_id: job.arguments.first })
  end

  def perform(hour_review_id)
    Airtable::YswsExport.call(HourReview.find(hour_review_id))
  end
end
