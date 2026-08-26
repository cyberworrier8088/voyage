# frozen_string_literal: true

module Airtable
  # Puts one approval round in the programme's YSWS submission base.
  #
  # Only ever called for a round whose submission has passed both stages of
  # review, and only once per round: the record id comes back and is kept, so a
  # retry after a partial failure does not write the row twice.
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

      # The lock closes the other duplicate window: two exporters racing the
      # same round would both pass an unlocked `exported?` check and both write
      # a row. Second one in finds the flag already set.
      review.with_lock do
        return skip("already exported") if review.exported?

        config = Rails.application.config.airtable
        record_id = Client.new(base_id: config.ysws_base_id)
                          .create(table: config.ysws_table, fields: YswsRow.for(review))

        begin
          review.update!(airtable_record_id: record_id, exported_at: Time.current)
        rescue ActiveRecord::Error => e
          # The Airtable row exists NOW. Swallowing this into a plain retry
          # would write it twice; reporting it names the record id so a human
          # can finish the marking without a second row.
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
      # Raised, not swallowed: this one is worth retrying, and the job above it
      # is where the retrying belongs. Nothing a participant sees depends on it.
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
