# frozen_string_literal: true

# Rounded to a hundredth of an hour, which is what the review form, the ledger views and the Airtable export all quote.
module Hours
  extend ActiveSupport::Concern

  def hours(seconds) = (seconds.to_i / 3600.0).round(2)
end
