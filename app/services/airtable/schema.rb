# frozen_string_literal: true

module Airtable
  module Schema
    # Must lead each table: Airtable's primary field is always the first field, and can't be a date.
    USER_KEY = "User ID"
    TRANSACTION_KEY = "Transaction ID"
    RSVP_KEY = "Email"

    USER_ATTRIBUTES = [
      { name: USER_KEY, type: "singleLineText" },
      { name: "Email", type: "email" },
      { name: "Slack ID", type: "singleLineText" },
      { name: "Country", type: "singleLineText" },
      { name: "Birthday", type: "date", options: { dateFormat: { name: "iso" } } },
      { name: "Suspended At", type: "dateTime",
        options: { dateFormat: { name: "iso" }, timeFormat: { name: "24hour" }, timeZone: "utc" } },
      { name: "First Name", type: "singleLineText" },
      { name: "Coins", type: "number", options: { precision: 0 } },
      { name: "Draft Title", type: "singleLineText" },
      { name: "Draft Hours", type: "number", options: { precision: 0 } }
    ].freeze

    TRANSACTION_FIELDS = [
      { name: TRANSACTION_KEY, type: "singleLineText" },
      { name: USER_KEY, type: "singleLineText" },
      { name: "Item", type: "singleLineText" },
      { name: "Quantity", type: "number", options: { precision: 0 } },
      { name: "Region", type: "singleLineText" },
      { name: "Coins", type: "number", options: { precision: 0 } },
      { name: "Status", type: "singleSelect",
        options: { choices: [ { name: "pending" }, { name: "fulfilled" },
                              { name: "refunded" }, { name: "cancelled" } ] } },
      { name: "Purchased At", type: "dateTime",
        options: { dateFormat: { name: "iso" }, timeFormat: { name: "24hour" },
                   timeZone: "utc" } },
      { name: "Fulfilled At", type: "dateTime",
        options: { dateFormat: { name: "iso" }, timeFormat: { name: "24hour" },
                   timeZone: "utc" } },
      { name: "Refunded At", type: "dateTime",
        options: { dateFormat: { name: "iso" }, timeFormat: { name: "24hour" },
                   timeZone: "utc" } },
      { name: "User Note", type: "multilineText" },
      { name: "Admin Note", type: "multilineText" }
    ].freeze

    RSVP_FIELDS = [
      { name: RSVP_KEY, type: "email" },
      { name: "RSVPed At", type: "dateTime",
        options: { dateFormat: { name: "iso" }, timeFormat: { name: "24hour" },
                   timeZone: "utc" } }
    ].freeze

    def self.prefix = Rails.application.config.airtable.field_prefix

    def self.users_table = Rails.application.config.airtable.users_table

    def self.transactions_table = Rails.application.config.airtable.transactions_table

    def self.rsvps_table = Rails.application.config.airtable.rsvps_table

    def self.field_name(task) = "#{prefix} - #{task.airtable_field}"

    def self.timestamp_field(name)
      { name: name, type: "dateTime",
        options: { dateFormat: { name: "iso" }, timeFormat: { name: "24hour" }, timeZone: "utc" } }
    end

    def self.quest_fields = Quests.synced.map { |task| timestamp_field(field_name(task)) }

    def self.win_back_fields = WinBack::TRIGGERS.map { |trigger| timestamp_field(field_name(trigger)) }

    def self.audience_fields = UserRow::AUDIENCES.keys.map { |name| timestamp_field("#{prefix} - #{name}") }

    def self.event_fields = LoopsEvent::KEYS.map { |key| timestamp_field("#{prefix} - #{LoopsEvent.airtable_field(key)}") }

    VALUE_TYPES = {
      text: { type: "singleLineText" }, long_text: { type: "multilineText" }, url: { type: "url" },
      number: { type: "number", options: { precision: 0 } }, decimal: { type: "number", options: { precision: 1 } }
    }.freeze

    def self.event_value_fields = LoopsEvent::VALUE_FIELDS.map { |name, kind| { name: name, **VALUE_TYPES.fetch(kind) } }

    def self.user_fields = USER_ATTRIBUTES + event_value_fields + quest_fields + win_back_fields + audience_fields + event_fields

    # Loops properties are created by hand to match a column, and can't be renamed once created.
    # "Loops - voyageX" maps to voyageX; any other column maps to its lowerCamelCase name ("Order URL" -> orderUrl).
    def self.loops_property(column)
      return column.delete_prefix("#{prefix} - ") if column.start_with?("#{prefix} - ")

      column.split.map(&:downcase).each_with_index.map { |word, i| i.zero? ? word : word.capitalize }.join
    end

    def self.tables
      { users_table => user_fields, transactions_table => TRANSACTION_FIELDS, rsvps_table => RSVP_FIELDS }
    end
  end
end
