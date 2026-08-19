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
  retry_on Airtable::Client::Error, wait: :polynomially_longer, attempts: 5

  def perform(hour_review_id)
    Airtable::YswsExport.call(HourReview.find(hour_review_id))
  end
end
