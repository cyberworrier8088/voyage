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
        options: { dateFormat: { name: "iso" }, timeFormat: { name: "24hour" }, timeZone: "utc" } }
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

    SIGN_UP_PROPERTY = "voyageSignUpAt"
    RSVP_PROPERTY = "voyageRsvpAt"
    FIRST_NAME_PROPERTY = "voyageFirstName"

    def self.prefix = Rails.application.config.airtable.field_prefix

    def self.users_table = Rails.application.config.airtable.users_table

    def self.transactions_table = Rails.application.config.airtable.transactions_table

    def self.rsvps_table = Rails.application.config.airtable.rsvps_table

    # Email Tools copies only columns named "Loops - <property>" to Loops, under that property name.
    def self.loops_column(property) = "#{prefix} - #{property}"

    def self.field_name(task) = loops_column(task.airtable_field)

    def self.timestamp_field(name)
      { name: name, type: "dateTime",
        options: { dateFormat: { name: "iso" }, timeFormat: { name: "24hour" }, timeZone: "utc" } }
    end

    def self.quest_fields = Quests.synced.map { |task| timestamp_field(field_name(task)) }

    def self.win_back_fields = WinBack::TRIGGERS.map { |trigger| timestamp_field(field_name(trigger)) }

    def self.audience_fields = UserRow::AUDIENCES.keys.map { |name| timestamp_field(loops_column(name)) }

    def self.event_fields = LoopsEvent::KEYS.map { |key| timestamp_field(loops_column(LoopsEvent.timestamp_property(key))) }

    def self.member_fields
      [
        { name: loops_column(FIRST_NAME_PROPERTY), type: "singleLineText" },
        { name: loops_column("voyageCoins"), type: "number", options: { precision: 0 } },
        { name: loops_column("voyageDraftTitle"), type: "singleLineText" },
        { name: loops_column("voyageDraftHours"), type: "number", options: { precision: 0 } },
        timestamp_field(loops_column(SIGN_UP_PROPERTY)),
        timestamp_field(loops_column("voyageSuspendedAt")),
        timestamp_field(loops_column(LoopsSyncCheckJob::PROPERTY))
      ]
    end

    # Text, not number, so an ID never renders with a thousands separator.
    def self.event_value_fields
      LoopsEvent.properties.map do |property|
        { name: loops_column(property), type: property.end_with?("Reason") ? "multilineText" : "singleLineText" }
      end
    end

    def self.user_fields
      USER_ATTRIBUTES + member_fields + event_value_fields + quest_fields + win_back_fields + audience_fields + event_fields
    end

    # Not SIGN_UP_PROPERTY: that starts the welcome workflows, which an RSVP must not get before launch.
    def self.rsvp_fields
      [ { name: RSVP_KEY, type: "email" }, timestamp_field("RSVPed At"), timestamp_field(loops_column(RSVP_PROPERTY)),
        { name: loops_column(FIRST_NAME_PROPERTY), type: "singleLineText" } ]
    end

    def self.tables
      { users_table => user_fields, transactions_table => TRANSACTION_FIELDS, rsvps_table => rsvp_fields }
    end
  end
end
