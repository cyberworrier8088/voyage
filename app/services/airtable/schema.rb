# frozen_string_literal: true

module Airtable
  # What the tables look like, in one place, because the sweep and the setup
  # task have to agree. Two sources of truth is how a sync starts writing to a
  # column that does not exist.
  #
  # Field shapes are Airtable's own: `{ name:, type:, options: }`, the same
  # objects the metadata API takes when creating a table or adding a field.
  module Schema
    # The merge key. Airtable makes the first field of a table its primary
    # field, and a primary field cannot be a date, so this has to lead.
    USER_KEY = "User ID"
    TRANSACTION_KEY = "Transaction ID"

    # Identity is plain-named. Only the milestones carry the programme prefix,
    # because those are the checkpoints read across programmes.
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

    # "Loops - voyageShippedFirstProject". The prefix is configuration and the
    # camelCase half belongs to the quest, so renaming the programme does not
    # touch the catalogue.
    def self.field_name(task) = "#{prefix} - #{task.airtable_field}"

    def self.quest_fields
      Quests.synced.map do |task|
        { name: field_name(task), type: "dateTime",
          options: { dateFormat: { name: "iso" }, timeFormat: { name: "24hour" },
                     timeZone: "utc" } }
      end
    end

    def self.user_fields = USER_ATTRIBUTES + quest_fields

    # Name to field spec, for both tables, which is what the setup task
    # compares the live base against.
    def self.tables
      { users_table => user_fields, transactions_table => TRANSACTION_FIELDS }
    end
  end
end
