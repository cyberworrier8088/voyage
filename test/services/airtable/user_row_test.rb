# frozen_string_literal: true

require "test_helper"

module Airtable
  class UserRowTest < ActiveSupport::TestCase
    test "carries the identity fields under plain names" do
      user = create_user(email: "maker@example.com", country: "GB",
                         birthday: Date.new(2009, 3, 4))
      row = UserRow.for(user)

      assert_equal user.id.to_s, row["User ID"]
      assert_equal "maker@example.com", row["Email"]
      assert_equal "GB", row["Country"]
      assert_equal "2009-03-04", row["Birthday"]
    end

    test "a milestone is empty until it is reached" do
      user = create_user
      field = Schema.field_name(Quests.find("ship_one"))

      assert_includes UserRow.for(user).keys, field
      assert_nil UserRow.for(user)[field]
    end

    test "a milestone reports when it was reached" do
      user = create_user
      award = travel_to(3.days.ago) { Award.grant!(user: user, kind: :shipped) }

      assert_equal award.created_at.utc.iso8601,
                   UserRow.for(user)[Schema.field_name(Quests.find("ship_one"))]
    end

    test "a quest wanting three reports the third and not the first" do
      user = create_user
      first = create_project(user: user)
      travel_to(3.days.ago) { first.ship! actor: user }
      last = nil
      travel_to(1.day.ago) do
        2.times { last = create_shipped_project(user: user) }
      end

      third = Award.where(user: user, kind: :shipped).order(:created_at, :id).last

      assert_equal third.created_at.utc.iso8601,
                   UserRow.for(user)[Schema.field_name(Quests.find("ship_three"))]
      assert_not_nil last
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
      assert_equal [ "User ID", "Email", "Country", "Birthday" ], plain
    end

    test "the digest moves when the row does and holds still when it does not" do
      user = create_user
      was = UserRow.digest_for(user)

      assert_equal was, UserRow.digest_for(user)

      Award.grant!(user: user, kind: :shipped)

      assert_not_equal was, UserRow.digest_for(user.reload)
    end
  end
end
