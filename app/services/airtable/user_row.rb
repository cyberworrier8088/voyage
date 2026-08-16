# frozen_string_literal: true

module Airtable
  # One user as Airtable sees them: the identity fields, and a datetime per
  # quest saying when they reached it.
  class UserRow
    # Bumped whenever the shape of a row changes. Part of the digest, so adding
    # a field or renaming the prefix re-pushes everybody rather than leaving
    # half the base on the old shape.
    VERSION = 2

    def initialize(user)
      @user = user
    end

    def self.for(user) = new(user).fields

    # Compared against `users.airtable_digest` to answer "is the copy over
    # there already the truth", without sending it to find out.
    def self.digest_for(user)
      Digest::SHA256.hexdigest([ VERSION, self.for(user).to_json ].join(" "))[0, 16]
    end

    def fields
      attributes.merge(milestones)
    end

    private

    attr_reader :user

    def attributes
      {
        Schema::USER_KEY => user.id.to_s,
        "Email" => user.email,
        "Slack ID" => user.slack_id,
        "Country" => user.country,
        "Birthday" => user.birthday&.iso8601
      }
    end

    # Written even when nil: a quest that was somehow undone should empty its
    # cell rather than leave a date that is no longer true.
    def milestones
      Quests.synced.index_by { |task| Schema.field_name(task) }
            .transform_values { |task| Quests.completed_at(user, task)&.utc&.iso8601 }
    end
  end
end
