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

    test "each users column has one Loops property name, which the email templates use as their tag" do
      assert_equal "firstName", Schema.loops_property("First Name")
      assert_equal "orderItemImageUrl", Schema.loops_property("Order Item Image URL")
      assert_equal "voyageOrderShipped", Schema.loops_property("#{Schema.prefix} - voyageOrderShipped")

      properties = Schema.user_fields.map { |field| Schema.loops_property(field[:name]) }
      assert_equal properties.uniq, properties
    end

    test "the merge key leads, because Airtable makes the first field primary" do
      assert_equal Schema::USER_KEY, Schema.user_fields.first[:name]
      assert_equal Schema::TRANSACTION_KEY, Schema::TRANSACTION_FIELDS.first[:name]
    end
  end
end
