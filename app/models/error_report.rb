# frozen_string_literal: true

# Something that failed where nobody was watching.
#
# Not a replacement for the log: this is the short list of failures an admin
# has to do something about — an export that never reached Airtable, a
# submission that never reached Joe — surfaced where an admin already looks
# rather than in a file on the server.
#
# Rows are deduplicated on a fingerprint of the source and the message, so an
# integration that is broken for a day is one row with a count on it. Dealing
# with one dismisses it; the same failure happening again brings it back,
# because a recurrence is not something anybody dealt with.
class ErrorReport < ApplicationRecord
  belongs_to :subject, polymorphic: true, optional: true

  validates :source, :message, :fingerprint, presence: true

  scope :open, -> { where(dismissed_at: nil) }
  scope :newest_first, -> { order(last_seen_at: :desc) }

  # `error` is an exception; `message` is for a failure that is not one. The
  # digits in a message are blanked before fingerprinting, so the same failure
  # about two different records is one row rather than one row each.
  def self.record(source:, error: nil, message: nil, subject: nil)
    text = message.presence || [ error&.class&.name, error&.message ].compact.join(": ")
    return nil if text.blank?

    row = find_or_initialize_by(fingerprint: fingerprint_for(source, text))
    row.assign_attributes(source: source.to_s, message: text.truncate(1_000),
                          last_seen_at: Time.current, dismissed_at: nil)
    # Only written when this call has them. The same failure recorded a second
    # time without a record or without a backtrace should not empty the row
    # that had one.
    row.subject = subject if subject
    row.details = backtrace(error) || row.details
    row.first_seen_at ||= Time.current
    row.occurrences = row.persisted? ? row.occurrences + 1 : 1
    row.save!
    row
  rescue StandardError => e
    # Recording a failure must never be the thing that fails a request or a
    # job. The log is still there.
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

  # What the row is about, when it is about something. Named rather than linked
  # because the subject may since have been deleted.
  def subject_label
    return nil if subject_type.blank?

    "#{subject_type} ##{subject_id}"
  end
end
