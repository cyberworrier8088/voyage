# frozen_string_literal: true

# Writes one shop order to the transactions base, on the way out of the till
# and again whenever an admin fulfils or refunds it. An upsert on the order id,
# so the base carries the current state of the order rather than a row per
# status change.
class ShopTransactionJob < ApplicationJob
  queue_as :default

  discard_on ActiveRecord::RecordNotFound

  retry_on Airtable::Client::Error, wait: :polynomially_longer, attempts: 5 do |job, error|
    ErrorReport.record(
      source: job.class.name, error: error,
      subject: ShopOrder.find_by(id: job.arguments.first)
    )
  end

  discard_on Airtable::Client::NotConfigured do |_job, error|
    Rails.logger.info("[airtable] transactions not configured, skipped: #{error.message}")
  end

  def perform(order_id)
    order = ShopOrder.find(order_id)
    return unless Airtable::Client.configured?

    client = Airtable::Client.new
    client.upsert(table: Airtable::Schema.transactions_table,
                  records: [ Airtable::TransactionRow.for(order) ],
                  merge_on: Airtable::Schema::TRANSACTION_KEY)
  end
end
