# frozen_string_literal: true

# The latest event of each kind for a member, synced to Airtable so a Loops workflow can email about it.
# Recorded whatever the member's Slack settings are, since the email doesn't depend on them.
class LoopsEvent < ApplicationRecord
  belongs_to :user

  KEYS = %w[
    project_approved project_rejected reward_released integrity_failed approval_reversed hours_corrected
    reviewer_message staff_message
    order_placed order_approved order_shipped order_on_hold order_rejected order_refunded
    campaign_complete
  ].freeze

  # Airtable column => type. Loops skips an email whose tag is empty, so notes always get a value.
  VALUE_FIELDS = {
    "Review Project ID" => :number, "Review Project Title" => :text, "Review Project URL" => :url,
    "Review Coins" => :number,
    "Review Coins Removed" => :number, "Review Note" => :long_text,
    "Review Hours Before" => :decimal, "Review Hours After" => :decimal,
    "Message Sender" => :text, "Message Text" => :long_text,
    "Order ID" => :number, "Order Item Name" => :text, "Order Item Image URL" => :url, "Order Total" => :text,
    "Order Note" => :long_text, "Order URL" => :url,
    "Campaign Name" => :text, "Campaign URL" => :url
  }.freeze

  NOTE_FALLBACK = "No note this time."
  NOTE_FIELDS = [ "Review Note", "Order Note" ].freeze

  def self.airtable_field(key) = "voyage#{key.camelize}"

  # An upsert skips validations, so the key and fields are checked here.
  def self.record!(user, key, values = {})
    key = key.to_s
    raise ArgumentError, "unknown Loops event #{key}" unless KEYS.include?(key)
    unknown = values.keys - VALUE_FIELDS.keys
    raise ArgumentError, "unknown Loops fields #{unknown.join(', ')}" if unknown.any?

    NOTE_FIELDS.each { |name| values[name] = values[name].presence || NOTE_FALLBACK if values.key?(name) }
    upsert({ user_id: user.id, key: key, data: values.compact, occurred_at: Time.current },
           unique_by: %i[user_id key])
  end
end
