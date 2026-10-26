# frozen_string_literal: true

require "test_helper"

module Airtable
  class UserRowTest < ActiveSupport::TestCase
    test "a milestone reports when it was reached" do
      user = create_user
      entry = travel_to(3.days.ago) { LedgerEntry.grant!(user: user, kind: :shipped) }

      assert_equal entry.created_at.utc.iso8601,
                   UserRow.for(user)[Schema.field_name(Quests.find("ship_one"))]
    end

    test "milestone and win-back columns carry the programme prefix and identity columns do not" do
      row = UserRow.for(create_user)
      prefixed, plain = row.keys.partition { |name| name.start_with?("#{Schema.prefix} - ") }

      assert_equal Quests.synced.length + WinBack::TRIGGERS.length, prefixed.length
      assert_equal [ "User ID", "Email", "Slack ID", "Country", "Birthday" ], plain
    end
  end
end
