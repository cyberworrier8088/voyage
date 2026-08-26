# frozen_string_literal: true

# The one seconds-to-hours conversion every model that shows time was writing
# out by hand. Rounded to a tenth of an hour, which is what the review form,
# the ledger views and the Airtable export all quote.
module Hours
  extend ActiveSupport::Concern

  def hours(seconds) = (seconds.to_i / 3600.0).round(1)
end
