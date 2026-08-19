# frozen_string_literal: true

# One entry in the admin audit trail. Appended, never altered, like every other
# record of something that happened.
class AdminAction < ApplicationRecord
  belongs_to :actor, class_name: "User"
  belongs_to :target, polymorphic: true

  # Fields worth an entry when an admin changes them on somebody else's
  # account. A whitelist and not "everything that moved": `name` and `email`
  # are copied from the provider on every sign-in, so trailing them would fill
  # the log with entries no admin caused.
  #
  # `role` is the one that matters. It is the only field on this form that
  # hands out power, and `hackatime_start_on` is the one that quietly changes
  # how much of somebody's work counts.
  # `username` and `profile_public` are here because both are public-facing and
  # both are things an admin may have to change on somebody else's account. A
  # forced rename is exactly the kind of edit the person it happened to should
  # be able to see a record of.
  # `birthday` and `country` are here for the same reason as the rest: they are
  # what the Airtable export reports, so a hand correction to either should
  # leave a record of who made it.
  USER_FIELDS = %w[role hackatime_start_on hackatime_user_id verification_status
                   ysws_eligible aged_out slack_id username profile_public
                   birthday country].freeze

  validates :action, presence: true

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }

  def readonly? = persisted?

  # Nothing to record is the common case, since most saves touch nothing on
  # the list, so this returns nil rather than writing an empty row.
  def self.record(actor:, target:, action:, changes: {})
    return nil if actor.blank?

    create!(actor: actor, target: target, action: action,
            details: changes.presence)
  end

  # `saved_changes`, filtered to the fields worth keeping and reshaped into the
  # `from`/`to` pairs ProjectEvent#details already uses.
  # Both sides are normalised to a string-or-nil, and a pair that comes out
  # equal is dropped: a text field saved as "" where it was nil is a change
  # Active Record notices and a reader would not, and an audit log that reports
  # those is one people learn to skim past.
  def self.diff(record, fields)
    record.saved_changes.slice(*fields).filter_map do |field, (before, after)|
      from = before.to_s.presence
      to = after.to_s.presence
      next if from == to

      [ field, { "from" => from, "to" => to } ]
    end.to_h
  end
end
