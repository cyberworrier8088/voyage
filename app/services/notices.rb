# frozen_string_literal: true

module Notices
  def self.routes = Rails.application.routes.url_helpers

  Standing = Data.define(:rank, :badge_keys) do
    def self.take(user)
      new(rank: user.rank, badge_keys: user.badges.pluck(:key).to_set)
    end
  end

  class << self
    def standing_change(user, alone: false)
      before = Standing.take(user)
      yield
      user.reload
      lines = standing_lines(user, before)

      deliver_standing(user, lines) if alone && lines.any?
      lines
    end

    def welcome(user)
      Notice.deliver(
        user: user, category: :welcome, path: routes.overview_path,
        text: "Welcome to #{Keep::NAME}, #{user.display_name}. " \
              "First thing to do is ship something: put together a submission " \
              "with a screenshot, then send it to a reviewer."
      )
    end

    def verdict(project, verdict:, reason:, extra: [], anchor: nil)
      approved = verdict.to_sym == :approved

      lead = if approved
        held = project.integrity_blocking?
        "Your submission #{project.title.inspect} was approved!" +
          (held ? " The integrity check on your tracked time is still running, " \
                  "so the payout is not in yet. You will hear as soon as it clears." : "")
      else
        "Your submission #{project.title.inspect} was rejected. " \
        "It is back in your hands so you can fix it up and send it again."
      end

      Notice.deliver(
        user: project.user, category: :verdict,
        path: routes.project_path(project, anchor: anchor),
        text: [ lead, reason.presence&.then { |r| "The reviewer wrote:\n>#{quote(r)}" }, *extra ]
              .compact.join("\n\n")
      )
    end

    # Explicit about the amounts so nobody discovers a dip on the coins page unexplained.
    def reverted(project, reason:, coins: 0, gems: 0, extra: [])
      taken = []
      taken << "#{coins} coins" if coins.positive?
      taken << "#{gems} #{'gem'.pluralize(gems)}" if gems.positive?

      lead = "The approval on #{project.title.inspect} was reverted after a second look" +
             (taken.any? ? ", and #{taken.to_sentence} went back with it." : ".") +
             " It is back in your hands, you can edit it and ship it again."

      Notice.deliver(
        user: project.user, category: :verdict, path: routes.project_path(project),
        text: [ lead, reason.presence&.then { |r| "The reason given:\n>#{quote(r)}" }, *extra ]
              .compact.join("\n\n")
      )
    end

    def integrity_passed(project)
      Notice.deliver(
        user: project.user, category: :verdict, path: routes.project_path(project),
        text: "#{project.title.inspect} passed the integrity check, the time tracked " \
              "against it looks legitimate. A reviewer still has to read the work itself."
      )
    end

    def released(project, coins: nil, gems: nil, extra: [])
      paid = []
      paid << "#{coins} coins" if coins.to_i.positive?
      paid << "#{gems} #{'gem'.pluralize(gems.to_i)} for high quality work" if gems.to_i.positive?

      lead = "#{project.title.inspect} is through both stages of review" \
             "#{paid.any? ? ", and #{paid.to_sentence} are yours!" : "."}"

      Notice.deliver(
        user: project.user, category: :verdict, path: routes.project_path(project),
        text: [ lead, *extra ].compact.join("\n\n")
      )
    end

    def review_returned(review_return)
      review = review_return.hour_review

      Notice.deliver(
        user: review.reviewer, category: :reviewer,
        path: routes.review_project_path(review.project),
        text: "Your review of #{review.project.title.inspect} was sent back by an admin. " \
              "The approval stands, but the justification needs a rewrite.\n\n" \
              "The reason given:\n>#{quote(review_return.reason)}"
      )
    end

    def unified_message(user, text:, project:, to_reviewer:)
      category = to_reviewer ? :reviewer : :verdict
      path = to_reviewer ? routes.review_project_path(project) : routes.project_path(project)

      Notice.deliver(
        user: user, category: category, path: path,
        text: "An admin looking at #{project.title.inspect} wrote you this:\n>#{quote(text)}"
      )
    end

    # `paid:` distinguishes "paid now" from "counted, waiting on the verdict"; this is the only place that's said.
    def devlog(devlog, approved:, note: nil, paid: false, extra: [])
      anchor = devlog.event&.anchor
      lead = if approved && paid
        "Your devlog on #{devlog.project.title.inspect} was approved, and the coins are yours!"
      elsif approved
        "Your devlog on #{devlog.project.title.inspect} was approved. The coins land " \
        "with the submission once a reviewer approves that too."
      else
        "Your devlog on #{devlog.project.title.inspect} was rejected. " \
        "You do not lose anything, and you can write the next one as soon as you have the hours."
      end

      Notice.deliver(
        user: devlog.user, category: :devlog,
        path: routes.project_path(devlog.project, anchor: anchor),
        text: [ lead, note.presence&.then { |n| "The reviewer wrote:\n>#{quote(n)}" }, *extra ]
              .compact.join("\n\n")
      )
    end

    def mention(user, by:, path:)
      Notice.deliver(
        user: user, category: :mention, path: path,
        text: "#{by.display_name} mentioned you in #{Keep::NAME}."
      )
    end

    def grant(entry)
      path = entry.user.username.presence&.then { |name| routes.profile_path(name) } ||
             routes.overview_path
      amount = "#{entry.coins.abs} #{'coin'.pluralize(entry.coins.abs)}"
      lead = entry.coins.negative? ? "Your balance went down by #{amount}." : "You got #{amount}."

      Notice.deliver(
        user: entry.user, category: :grant, path: path,
        text: "#{lead}\n\nHere is why:\n>#{quote(entry.reason)}"
      )
    end

    def order_placed(order)
      path = routes.shop_order_path(order)
      lead = "You ordered #{order_summary(order)}.\n" \
             "You can keep track of its progress in <#{path}|your inventory>."

      Notice.deliver(
        user: order.user, category: :shop, path: path, link_label: "View order",
        title: "Order ##{order.id} placed",
        text: [ lead, order.user_note.presence&.then { |n| "*Your note on the order*\n>#{quote(n)}" } ]
              .compact.join("\n\n"),
        fields: { "Total" => order.price_line, "Shop region" => ShopItemRegion::LABELS.fetch(order.region) }
      )
    end

    # The fulfiller's note is where tracking numbers and carrier details land, so it goes out in full.
    def order_fulfilled(order)
      Notice.deliver(
        user: order.user, category: :shop, path: routes.shop_order_path(order), link_label: "View order",
        title: "Order ##{order.id} is on its way",
        text: [ "#{order_summary(order)} has been fulfilled and is on its way to you.",
                order.external_note.presence&.then { |n| "*The fulfiller wrote*\n>#{quote(n)}" } ]
              .compact.join("\n\n")
      )
    end

    def order_refunded(order)
      Notice.deliver(
        user: order.user, category: :shop, path: routes.shop_order_path(order), link_label: "View order",
        title: "Order ##{order.id} refunded",
        text: "#{order_summary(order)} was refunded.\n" \
              "#{order.price_line} #{order.total_coins == 1 && order.total_gems.zero? ? 'was' : 'were'} " \
              "refunded to your balance."
      )
    end

    def campaign_step(enrollment, step, next_step:)
      campaign = enrollment.campaign

      Notice.deliver(
        user: enrollment.user, category: :campaign,
        path: routes.map_region_path(campaign.region_id),
        text: [ "You finished a step on #{campaign.title}: #{step.descriptor}",
                next_step&.then { |n| "Next: #{n.descriptor}" } ].compact.join("\n\n")
      )
    end

    def campaign_complete(enrollment, extra: [])
      campaign = enrollment.campaign
      won = []
      won << "#{campaign.gem_reward} #{'gem'.pluralize(campaign.gem_reward)}" if campaign.gem_reward.positive?
      won << "the #{campaign.badge_name} badge" if campaign.badge_name.present?

      lead = "You have beaten #{campaign.title}" +
             (won.any? ? ", and #{won.to_sentence} are yours!" : "!")
      merch = campaign.reward_item&.then do |item|
        "#{item.name} is waiting on the region page, claim it there or pass on it."
      end

      Notice.deliver(
        user: enrollment.user, category: :campaign,
        path: routes.map_region_path(campaign.region_id),
        text: [ lead, merch, *extra ].compact.join("\n\n")
      )
    end

    def streak_at_risk(user)
      Notice.deliver(
        user: user, category: :streak, path: routes.overview_path,
        text: "You have not logged any tracked time today.\n\n" \
              "Your streak is at #{user.streak_days} #{'day'.pluralize(user.streak_days)}. " \
              "Any tracked work today keeps it going."
      )
    end

    def streak_ended(user, was:)
      Notice.deliver(
        user: user, category: :streak, path: routes.overview_path,
        text: "Your streak of #{was} #{'day'.pluralize(was)} just ended. " \
              "You keep everything you earned during it, and the next one starts " \
              "the next day you put in work."
      )
    end

    def circuit_invited(invitation)
      circuit = invitation.circuit
      Notice.deliver(
        user: invitation.invitee, category: :circuit, path: routes.circuit_path,
        text: "#{invitation.inviter.display_name} invited you to their circuit, #{escape(circuit.name)}. " \
              "Everyone in it logs #{Setting.current.circuit_threshold_hours}h a week, and when every " \
              "week's hours are approved the whole circuit gets paid. The invite is open for " \
              "#{CircuitInvitation::EXPIRY.inspect}."
      )
    end

    def circuit_gold(member)
      week = member.circuit_week
      Notice.deliver(
        user: member.user, category: :circuit, path: routes.circuit_path,
        text: "Your hours for the #{week.label_in_sentence} in #{escape(week.circuit.name)} are approved: " \
              "you're gold. The coins land once the rest of the circuit is too."
      )
    end

    def circuit_completed(member, coins:)
      week = member.circuit_week
      Notice.deliver(
        user: member.user, category: :circuit, path: routes.circuit_path,
        text: "#{escape(week.circuit.name)} finished the #{week.label_in_sentence}: everyone's hours are " \
              "approved, and #{coins} #{'coin'.pluralize(coins)} are yours. " \
              "The circuit's streak is at #{week.circuit.current_streak}."
      )
    end

    private

    def deliver_standing(user, lines)
      Notice.deliver(user: user, category: :standing, path: routes.inventory_path,
                     text: lines.join("\n"))
    end

    def standing_lines(user, before)
      lines = []

      if user.rank != before.rank
        lines << "You're #{user.rank} now."
      end

      earned = user.badges.reject { |badge| before.badge_keys.include?(badge.key) }
      if earned.any?
        lines << "#{'New badge'.pluralize(earned.size)}: #{earned.map(&:name).to_sentence}."
      end

      lines
    end

    def quote(text) = escape(text.to_s.strip).gsub("\n", "\n>")

    # Slack mrkdwn reads `<...>` as a link or mention, so user-written text escapes these three.
    def escape(text) = text.to_s.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;")

    def order_summary(order)
      options = order.option_values.any? ? " (#{order.option_values.join(', ')})" : ""
      escape("#{order.quantity} × #{order.item_name}#{options}")
    end
  end
end
