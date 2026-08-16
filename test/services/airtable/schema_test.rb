# frozen_string_literal: true

require "test_helper"

module Airtable
  class SchemaTest < ActiveSupport::TestCase
    test "every quest with an Airtable name gets a column" do
      names = Schema.user_fields.map { |field| field[:name] }

      Quests.synced.each { |task| assert_includes names, Schema.field_name(task) }
    end

    test "no two columns share a name" do
      Schema.tables.each_value do |fields|
        names = fields.map { |field| field[:name] }
        assert_equal names.uniq, names
      end
    end

    test "the merge key leads, because Airtable makes the first field primary" do
      assert_equal Schema::USER_KEY, Schema.user_fields.first[:name]
      assert_equal Schema::TRANSACTION_KEY, Schema::TRANSACTION_FIELDS.first[:name]
    end

    test "the identity columns the sync writes all have a column" do
      names = Schema.user_fields.map { |field| field[:name] }

      [ "User ID", "Email", "Slack ID", "Country", "Birthday" ].each do |name|
        assert_includes names, name
      end
    end

    test "milestone columns are datetimes" do
      Schema.quest_fields.each { |field| assert_equal "dateTime", field[:type] }
    end

    test "only milestones carry the programme prefix" do
      Schema::USER_ATTRIBUTES.each do |field|
        assert_not field[:name].start_with?(Schema.prefix)
      end

      Schema.quest_fields.each do |field|
        assert field[:name].start_with?("#{Schema.prefix} - voyage")
      end
    end
  end
end
