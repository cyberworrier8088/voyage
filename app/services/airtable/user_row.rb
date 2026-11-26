# frozen_string_literal: true

module Airtable
  class UserRow
    # Part of the digest, so bumping it re-pushes everybody rather than leaving half the base on the old shape.
    VERSION = 5

    # Loops skips an email when one of its tags has no value, so the first name always needs one.
    NAME_FALLBACK = "there"

    # An upper bound, so the first sync after deploy doesn't put every old account in an audience.
    LOOK_BACK = WinBack::LOOK_BACK

    # Each value is when the state began, so Loops can filter by age.
    AUDIENCES = {
      "voyageOnboardingUnfinished" => ->(user) { user.created_at if !user.onboarded? && user.created_at >= LOOK_BACK.ago },
      "voyageAwaitingVerification" => lambda { |user|
        user.shop_orders.awaiting_verification.where(created_at: LOOK_BACK.ago..).minimum(:created_at)
      },
      "voyageTutorialStickersOrdered" => lambda { |user|
        user.shop_orders.where(status: %i[placed approved fulfilled], created_at: LOOK_BACK.ago..)
            .joins(:shop_item).where(shop_items: { tutorial_reward: true }).minimum(:created_at)
      }
    }.freeze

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
      loops = milestones.merge(win_back, audiences)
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
        "Suspended At" => user.suspended_at&.utc&.iso8601,
        "First Name" => user.postal_first_name.presence || user.username.presence || NAME_FALLBACK,
        "Coins" => user.spendable_coins,
        "Draft Title" => draft&.title,
        "Draft Hours" => draft&.tracked_hours&.round
      }
    end

    def draft
      return @draft if defined?(@draft)

      @draft = user.projects.real.draft.order(updated_at: :desc).first
    end

    def audiences
      AUDIENCES.to_h { |name, at| [ "#{Schema.prefix} - #{name}", at.call(user)&.utc&.iso8601 ] }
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
