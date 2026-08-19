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
      return skip("already exported") if review.exported?

      config = Rails.application.config.airtable
      record_id = Client.new(base_id: config.ysws_base_id)
                        .create(table: config.ysws_table, fields: YswsRow.for(review))

      review.update!(airtable_record_id: record_id, exported_at: Time.current)
      record_id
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
