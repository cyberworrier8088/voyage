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
  end
end
