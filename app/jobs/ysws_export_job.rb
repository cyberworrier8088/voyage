# frozen_string_literal: true

# Writes an approval round to the YSWS submission base, off the request that
# released it.
#
# Enqueued by Project#release_reward!, so it only ever runs for a submission
# that passed both stages. Safe to run twice: the export checks the record id
# it already stored.
class YswsExportJob < ApplicationJob
  queue_as :default

  discard_on ActiveRecord::RecordNotFound

  # Five goes at it, then a row on the admin dashboard: an export that gives up
  # quietly is a submission the programme's base never hears about, and nobody
  # would find out from the participant's side because nothing they see depends
  # on it.
  retry_on Airtable::Client::Error, wait: :polynomially_longer, attempts: 5 do |job, error|
    ErrorReport.record(
      source: job.class.name, error: error,
      subject: HourReview.find_by(id: job.arguments.first)
    )
  end

  def perform(hour_review_id)
    Airtable::YswsExport.call(HourReview.find(hour_review_id))
  end
end
