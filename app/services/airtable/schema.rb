# frozen_string_literal: true

module Airtable
  # Single source of truth for table shape, shared by the sweep and the setup
  # task. Field shapes are Airtable's own `{ name:, type:, options: }`, as
  # used by the metadata API.
  module Schema
    # Merge key. Must lead each table: Airtable's primary field is always the
    # first field, and a primary field can't be a date.
    USER_KEY = "User ID"
    TRANSACTION_KEY = "Transaction ID"

    USER_ATTRIBUTES = [
      { name: USER_KEY, type: "singleLineText" },
      { name: "Email", type: "email" },
      { name: "Slack ID", type: "singleLineText" },
      { name: "Country", type: "singleLineText" },
      { name: "Birthday", type: "date", options: { dateFormat: { name: "iso" } } }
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

    def self.prefix = Rails.application.config.airtable.field_prefix

    def self.users_table = Rails.application.config.airtable.users_table

    def self.transactions_table = Rails.application.config.airtable.transactions_table

    # e.g. "Loops - voyageShippedFirstProject". Prefix is config; the camelCase
    # half is the quest's own field name.
    def self.field_name(task) = "#{prefix} - #{task.airtable_field}"

    def self.quest_fields
      Quests.synced.map do |task|
        { name: field_name(task), type: "dateTime",
          options: { dateFormat: { name: "iso" }, timeFormat: { name: "24hour" },
                     timeZone: "utc" } }
      end
    end

    def self.user_fields = USER_ATTRIBUTES + quest_fields

    def self.tables
      { users_table => user_fields, transactions_table => TRANSACTION_FIELDS }
    end
  end
end
