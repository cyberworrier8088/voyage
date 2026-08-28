# frozen_string_literal: true

# Admin-facing list of background failures (failed exports, failed
# deliveries), not a replacement for the log. Rows dedupe on a fingerprint of
# source+message, so a day-long outage is one row with a count; dismissing a
# row clears it until the same failure recurs.
class ErrorReport < ApplicationRecord
  belongs_to :subject, polymorphic: true, optional: true

  validates :source, :message, :fingerprint, presence: true

  scope :open, -> { where(dismissed_at: nil) }
  scope :newest_first, -> { order(last_seen_at: :desc) }

  # `error` is an exception; `message` covers non-exception failures. Digits
  # are blanked before fingerprinting so the same failure on different
  # records dedupes into one row.
  def self.record(source:, error: nil, message: nil, subject: nil)
    text = message.presence || [ error&.class&.name, error&.message ].compact.join(": ")
    return nil if text.blank?

    row = find_or_initialize_by(fingerprint: fingerprint_for(source, text))
    row.assign_attributes(source: source.to_s, message: text.truncate(1_000),
                          last_seen_at: Time.current, dismissed_at: nil)
    # Only overwritten when present, so a recurrence without a subject/
    # backtrace doesn't blank out a row that previously had one.
    row.subject = subject if subject
    row.details = backtrace(error) || row.details
    row.first_seen_at ||= Time.current
    row.occurrences = row.persisted? ? row.occurrences + 1 : 1
    row.save!
    row
  rescue StandardError => e
    # Recording a failure must never itself fail the request/job.
    Rails.logger.error("[errors] could not record #{source}: #{e.message}")
    nil
  end

  def self.fingerprint_for(source, text)
    Digest::SHA256.hexdigest([ source, text.gsub(/\d+/, "#") ].join("|"))[0, 32]
  end

  def self.backtrace(error, lines: 5)
    return nil if error.nil?

    Array(error.backtrace).first(lines).join("\n").presence
  end

  def dismissed? = dismissed_at.present?

  def dismiss! = update!(dismissed_at: Time.current)

  # Named rather than linked — the subject record may have been deleted.
  def subject_label
    return nil if subject_type.blank?

    "#{subject_type} ##{subject_id}"
  end
end
