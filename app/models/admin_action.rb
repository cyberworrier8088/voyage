# frozen_string_literal: true

# One entry in the admin audit trail. Appended, never altered, like every other
# record of something that happened.
class AdminAction < ApplicationRecord
  belongs_to :actor, class_name: "User"
  belongs_to :target, polymorphic: true

  # Whitelist of fields worth an audit entry when an admin edits them —
  # excludes `name`/`email`, which are overwritten by the provider on every
  # sign-in and would fill the log with entries no admin caused.
  USER_FIELDS = %w[role hackatime_start_on hackatime_user_id verification_status
                   ysws_eligible ship_override aged_out slack_id username
                   profile_public birthday country].freeze

  validates :action, presence: true

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }

  def readonly? = persisted?

  def self.record(actor:, target:, action:, changes: {})
    return nil if actor.blank?

    create!(actor: actor, target: target, action: action,
            details: changes.presence)
  end

  # saved_changes reshaped into ProjectEvent#details' from/to pairs. Both
  # sides normalized to string-or-nil and dropped if equal, so a nil→""
  # no-op change (which AR notices but a reader wouldn't) isn't logged.
  def self.diff(record, fields)
    record.saved_changes.slice(*fields).filter_map do |field, (before, after)|
      from = before.to_s.presence
      to = after.to_s.presence
      next if from == to

      [ field, { "from" => from, "to" => to } ]
    end.to_h
  end
end
