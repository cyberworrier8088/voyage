# frozen_string_literal: true

module Airtable
  class UserRow
    # Part of the digest, so bumping it re-pushes everybody rather than leaving half the base on the old shape.
    VERSION = 4

    def initialize(user)
      @user = user
    end

    def self.for(user) = new(user).fields

    def self.digest_for(user) = digest(self.for(user))

    def self.digest(fields)
      Digest::SHA256.hexdigest([ VERSION, fields.to_json ].join(" "))[0, 16]
    end

    # Suspended users keep their row but lose every Loops timestamp, so no audience filter matches them.
    def fields
      loops = milestones.merge(win_back)
      loops.transform_values! { nil } if user.suspended?
      attributes.merge(loops)
    end

    private

    attr_reader :user

    def attributes
      {
        Schema::USER_KEY => user.id.to_s,
        "Email" => user.email,
        "Slack ID" => user.slack_id,
        "Country" => user.country,
        "Birthday" => user.birthday&.iso8601,
        "Suspended At" => user.suspended_at&.utc&.iso8601
      }
    end

    def milestones
      Quests.synced.index_by { |task| Schema.field_name(task) }
            .transform_values { |task| Quests.completed_at(user, task)&.utc&.iso8601 }
    end

    def win_back
      marked = WinBackMark.where(user: user).pluck(:key, :marked_at).to_h

      WinBack::TRIGGERS.to_h do |trigger|
        [ Schema.field_name(trigger), marked[trigger.key]&.utc&.iso8601 ]
      end
    end
  end
end
