# frozen_string_literal: true

require "test_helper"

module Airtable
  class UserRowTest < ActiveSupport::TestCase
    test "carries the identity fields under plain names" do
      user = create_user(email: "maker@example.com", country: "GB",
                         birthday: Date.new(2009, 3, 4), slack_id: "U123ABC")
      row = UserRow.for(user)

      assert_equal user.id.to_s, row["User ID"]
      assert_equal "maker@example.com", row["Email"]
      assert_equal "U123ABC", row["Slack ID"]
      assert_equal "GB", row["Country"]
      assert_equal "2009-03-04", row["Birthday"]
    end

    # Nobody is dropped from the export for not being in the workspace.
    test "an account with no Slack id still gets the column, empty" do
      row = UserRow.for(create_user(slack_id: nil))

      assert_includes row.keys, "Slack ID"
      assert_nil row["Slack ID"]
    end

    test "storing a Slack id moves the digest, so the sweep re-pushes the row" do
      user = create_user(slack_id: nil)
      was = UserRow.digest_for(user)

      user.update!(slack_id: "U123ABC")

      assert_not_equal was, UserRow.digest_for(user)
    end

    test "a milestone is empty until it is reached" do
      user = create_user
      field = Schema.field_name(Quests.find("ship_one"))

      assert_includes UserRow.for(user).keys, field
      assert_nil UserRow.for(user)[field]
    end

    test "a milestone reports when it was reached" do
      user = create_user
      entry = travel_to(3.days.ago) { LedgerEntry.grant!(user: user, kind: :shipped) }

      assert_equal entry.created_at.utc.iso8601,
                   UserRow.for(user)[Schema.field_name(Quests.find("ship_one"))]
    end

    # Only the quests worth reporting as checkpoints get a column. Shipping a
    # third project is the same event as shipping a first, counted again.
    test "a quest with no Airtable name gets no column" do
      row = UserRow.for(create_user)

      %w[ship_three draft_two].each do |key|
        task = Quests.find(key)

        assert_not task.synced?
        assert_not_includes row.keys, "#{Schema.prefix} - #{task.key}"
      end
    end

    test "an internal quest gets a column like any other" do
      user = create_user
      field = Schema.field_name(Quests.find("first_approval"))

      assert_includes UserRow.for(user).keys, field
    end

    test "milestone columns carry the programme prefix and identity columns do not" do
      row = UserRow.for(create_user)
      prefixed, plain = row.keys.partition { |name| name.start_with?("#{Schema.prefix} - ") }

      assert_equal Quests.synced.length, prefixed.length
      assert_equal [ "User ID", "Email", "Slack ID", "Country", "Birthday" ], plain
    end

    test "the digest moves when the row does and holds still when it does not" do
      user = create_user
      was = UserRow.digest_for(user)

      assert_equal was, UserRow.digest_for(user)

      LedgerEntry.grant!(user: user, kind: :shipped)

      assert_not_equal was, UserRow.digest_for(user.reload)
    end
  end
end
