# frozen_string_literal: true

module Airtable
  class UserRow
    # Part of the digest, so bumping it re-pushes everybody rather than leaving half the base on the old shape.
    VERSION = 8

    # Loops skips an email when one of its tags has no value, so the first name always needs one.
    NAME_FALLBACK = "fellow traveller"

    # An upper bound, so the first sync after deploy doesn't put every old account in an audience.
    LOOK_BACK = WinBack::LOOK_BACK

    # Each returns user id => when the state began, so Loops can filter by age.
    AUDIENCES = {
      "voyageOnboardingUnfinished" => lambda { |users|
        users.reject(&:onboarded?).select { |user| user.created_at >= LOOK_BACK.ago }.to_h { |user| [ user.id, user.created_at ] }
      },
      "voyageAwaitingVerification" => lambda { |users|
        ShopOrder.awaiting_verification.where(user_id: users.map(&:id), created_at: LOOK_BACK.ago..)
                 .group(:user_id).minimum(:created_at)
      },
      # Counted from release for an order that was held, so one released after the look-back window still sends.
      "voyageTutorialStickersOrdered" => lambda { |users|
        since = Arel.sql("COALESCE(shop_orders.released_at, shop_orders.created_at)")
        ShopOrder.where(user_id: users.map(&:id), status: %i[placed approved fulfilled])
                 .where("#{since} >= ?", LOOK_BACK.ago)
                 .joins(:shop_item).where(shop_items: { tutorial_reward: true }).group(:user_id).minimum(since)
      }
    }.freeze

    # Reads what the rows of many users need in one query each, so a sweep doesn't query per user.
    class Lookup
      def initialize(users)
        ids = users.map(&:id)
        @audiences = AUDIENCES.transform_values { |at| at.call(users) }
        @milestones = Quests.synced.to_h { |task| [ task.key, task.at&.call(ids) || {} ] }
        @earned = LedgerEntry.where(user_id: ids).group(:user_id).sum(:coins)
        @extras = LedgerEntry.where(user_id: ids, kind: LedgerEntry::EXTRA_KINDS).group(:user_id).sum(:coins)
        @shipping = LedgerEntry.where(user_id: ids, kind: LedgerEntry::SHIPPING_KINDS).group(:user_id).sum(:coins)
        @spent = ShopOrder.counted.joins(:shop_item).where(user_id: ids, shop_items: { tutorial_reward: false })
                          .group(:user_id).sum(:total_coins)
        @tutorial_ordered = ShopOrder.joins(:shop_item).where(user_id: ids, shop_items: { tutorial_reward: true })
                                     .distinct.pluck(:user_id).to_set
        @drafts = Project.real.draft.where(user_id: ids).includes(:hackatime_links)
                         .order(updated_at: :desc).group_by(&:user_id).transform_values(&:first)
        @marks = WinBackMark.where(user_id: ids).pluck(:user_id, :key, :marked_at)
                            .group_by(&:first).transform_values { |rows| rows.to_h { |_, key, at| [ key, at ] } }
        @events = LoopsEvent.where(user_id: ids).group_by(&:user_id)
        @shown = {}
      end

      # Memoized because the choice depends on the clock, and the job stamps the events this row was built from.
      def events(user)
        @shown[user.id] ||= LoopsEvent.shown(@events.fetch(user.id, []), promote: !user.suspended?)
      end

      def audience_at(name, user) = @audiences.fetch(name)[user.id]

      def milestone_at(task, user) = @milestones.fetch(task.key)[user.id]

      def draft(user) = @drafts[user.id]

      def marks(user) = @marks.fetch(user.id, {})

      # The same sum as User#spendable_coins.
      def coins(user)
        used = user.tutorial_reward_declined? || @tutorial_ordered.include?(user.id)
        available = @earned.fetch(user.id, 0) - @spent.fetch(user.id, 0) - (used ? ShopItem::TUTORIAL_PRICE : 0)
        available - LedgerEntry.held_coins(extras: @extras.fetch(user.id, 0), shipping: @shipping.fetch(user.id, 0),
                                           available: available)
      end
    end

    def initialize(user, lookup = Lookup.new([ user ]))
      @user = user
      @lookup = lookup
    end

    def self.for(user, lookup = Lookup.new([ user ])) = new(user, lookup).fields

    def self.digest_for(user) = digest(self.for(user))

    def self.digest(fields)
      Digest::SHA256.hexdigest([ VERSION, fields.to_json ].join(" "))[0, 16]
    end

    # Suspended users keep their row but lose every Loops timestamp, so no audience filter matches them.
    def fields
      loops = milestones.merge(win_back, audiences, event_stamps)
      loops.transform_values! { nil } if user.suspended?
      attributes.merge(event_values, loops)
    end

    private

    attr_reader :user, :lookup

    def attributes
      draft = lookup.draft(user)

      {
        Schema::USER_KEY => user.id.to_s,
        "Email" => user.email,
        "Slack ID" => user.slack_id,
        "Country" => user.country,
        "Birthday" => user.birthday&.iso8601,
        "Suspended At" => user.suspended_at&.utc&.iso8601,
        Schema.loops_column(Schema::FIRST_NAME_PROPERTY) => user.postal_first_name.presence || user.username.presence || NAME_FALLBACK,
        Schema.loops_column("voyageCoins") => lookup.coins(user),
        Schema.loops_column("voyageDraftTitle") => draft&.title,
        Schema.loops_column("voyageDraftHours") => draft&.tracked_hours&.round,
        # Loops workflows start on this, and they're held until launch.
        Schema.loops_column(Schema::SIGN_UP_PROPERTY) => (user.created_at.utc.iso8601 unless Setting.current.rsvp_stage?),
        Schema.loops_column("voyageSuspendedAt") => user.suspended_at&.utc&.iso8601,
        Schema.loops_column(LoopsSyncCheckJob::PROPERTY) => nil
      }
    end

    def audiences
      AUDIENCES.keys.to_h { |name| [ Schema.loops_column(name), lookup.audience_at(name, user)&.utc&.iso8601 ] }
    end

    def milestones
      Quests.synced.index_by { |task| Schema.field_name(task) }
            .transform_values { |task| lookup.milestone_at(task, user)&.utc&.iso8601 }
    end

    def event_stamps
      at = lookup.events(user).to_h { |event| [ event.key, event.occurred_at ] }

      LoopsEvent::KEYS.to_h do |key|
        [ Schema.loops_column(LoopsEvent.timestamp_property(key)), at[key]&.utc&.iso8601 ]
      end
    end

    def event_values
      data = lookup.events(user).map(&:data).reduce({}, :merge)
      LoopsEvent.properties.to_h { |property| [ Schema.loops_column(property), data[property] ] }
    end

    def win_back
      marked = lookup.marks(user)

      WinBack::TRIGGERS.to_h do |trigger|
        [ Schema.field_name(trigger), marked[trigger.key]&.utc&.iso8601 ]
      end
    end
  end
end
