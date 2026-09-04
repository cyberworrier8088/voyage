# frozen_string_literal: true

module Airtable
  # Writes one approved hour review to the programme's YSWS submission base.
  # Idempotent: the returned record id is kept, so a retry after partial
  # failure won't write the row twice.
  class YswsExport
    def self.call(review) = new(review).call

    def self.configured?
      Rails.application.config.airtable.pat.present? &&
        Rails.application.config.airtable.ysws_base_id.present?
    end

    def initialize(review)
      @review = review
    end

    def call
      return skip("the YSWS base is not configured") unless self.class.configured?

      # Locked so two concurrent exporters can't both pass `exported?` and
      # both write a row.
      review.with_lock do
        return skip("already exported") if review.exported?
        # An in-flight export job can race a revert; a reverted round must
        # never land in the base.
        return skip("the round was reverted") if review.reverted?

        config = Rails.application.config.airtable
        record_id = Client.new(base_id: config.ysws_base_id)
                          .create(table: config.ysws_table, fields: YswsRow.for(review))

        begin
          review.update!(airtable_record_id: record_id, exported_at: Time.current)
        rescue ActiveRecord::Error => e
          # The Airtable row already exists; a plain retry would duplicate it.
          # Report with the record id so a human can mark it exported manually.
          ErrorReport.record(
            source: self.class.name, error: e,
            message: "Airtable row #{record_id} written for hour review #{review.id}, " \
                     "but the review was not marked exported",
            subject: review
          )
        end

        record_id
      end
    rescue Client::Error => e
      # Re-raised so the calling job retries it.
      Rails.logger.warn("[airtable] could not export hour review #{review.id}: #{e.message}")
      raise
    end

    private

    attr_reader :review

    def skip(reason)
      Rails.logger.info("[airtable] skipped hour review #{review.id}: #{reason}")
      nil
    end
  end
end
