# frozen_string_literal: true

# Each method's message is app/views/notices/<method>.slack_message.slocks.
module Notices
  def self.routes = Rails.application.routes.url_helpers

  ORDER_STATE_EVENTS = { order_held: :order_on_hold, order_approved: :order_approved }.freeze

  Standing = Data.define(:level, :badge_keys) do
    def self.take(user)
      new(level: user.level, badge_keys: user.badges.pluck(:key).to_set)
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
      Notice.deliver(user: user, category: :welcome, template: :welcome, path: routes.overview_path)
    end

    def verdict(project, verdict:, reason:, extra: [], anchor: nil, hours: nil, coins: 0, gems: 0)
      approved = verdict.to_sym == :approved

      loops_project(project, approved ? :project_approved : :project_rejected,
                    "Review Coins" => (coins if approved), "Review Note" => reason)
      Notice.deliver(
        user: project.user, category: :verdict, template: :verdict,
        path: routes.project_path(project, anchor: anchor),
        project: project, approved: approved, held: approved && project.integrity_blocking?,
        check_failed: project.integrity_failed?, hours: hours, coins: coins, gems: gems,
        reason: reason, extra: extra
      )
    end

    # The suspension reason is a staff record and never goes in this message.
    def account_suspended(user, orders_held: 0)
      Notice.deliver(user: user, category: :staff, template: :account_suspended, path: routes.root_path,
                     link_label: "Open #{Keep::NAME}", orders_held: orders_held)
    end

    def account_unsuspended(user, orders_released: 0)
      Notice.deliver(user: user, category: :staff, template: :account_unsuspended, path: routes.root_path,
                     link_label: "Open #{Keep::NAME}", orders_released: orders_released)
    end

    def hackatime_banned(user, orders_held: 0)
      Notice.deliver(user: user, category: :staff, template: :hackatime_banned,
                     path: routes.hackatime_restriction_path, link_label: "Reconnect Hackatime",
                     orders_held: orders_held)
    end

    # The fraud service's reason and trust score are for staff only and never go in this message.
    def integrity_failed(project, coins: 0, gems: 0, orders_held: 0, extra: [])
      held = "Your open shop orders are on hold until then too." if orders_held.positive?
      bell(project.user, :project, project, "#{project.title} needs another review",
           [ removed(coins, gems), held ].compact_blank.join(" "), routes.project_path(project))
      loops_project(project, :integrity_failed, "Review Coins Removed" => coins)
      Notice.deliver(
        user: project.user, category: :verdict, template: :integrity_failed, path: routes.project_path(project),
        project: project, coins: coins, gems: gems, orders_held: orders_held, extra: extra
      )
    end

    # `repaid` is [coins before, coins after], or nil when the round's coins were unpaid or unchanged.
    def hours_corrected(review, from_hours:, repaid:, reason:)
      project = review.project
      hours = "#{from_hours} → #{review.approved_hours}"

      bell(project.user, :project, project, "We corrected the approved hours on #{project.title}",
           [ "#{hours} hours.", reason ].join(" "), routes.project_path(project))
      loops_project(project, :hours_corrected, "Review Hours Before" => from_hours,
                                               "Review Hours After" => review.approved_hours, "Review Note" => reason)
      Notice.deliver(
        user: project.user, category: :verdict, template: :hours_corrected, path: routes.project_path(project),
        project: project, hours: hours, repaid: repaid, paid: project.reward_released?,
        balance: project.user.reload.spendable_coins, reason: reason
      )
    end

    # Explicit about the amounts so nobody discovers a dip on the coins page unexplained.
    def reverted(project, reason:, coins: 0, gems: 0, extra: [])
      bell(project.user, :coins, project, "An admin reversed the approval of #{project.title}",
           [ removed(coins, gems), reason.presence ].compact.join(" "), routes.project_path(project))
      loops_project(project, :approval_reversed, "Review Coins Removed" => coins, "Review Note" => reason)
      Notice.deliver(
        user: project.user, category: :verdict, template: :reverted, path: routes.project_path(project),
        project: project, reason: reason, coins: coins, gems: gems, extra: extra
      )
    end

    def integrity_passed(project)
      bell(project.user, :project, project, "#{project.title} passed its integrity check", nil,
           routes.project_path(project))
      Notice.deliver(user: project.user, category: :verdict, template: :integrity_passed,
                     path: routes.project_path(project), project: project)
    end

    def released(project, coins: nil, gems: nil, extra: [])
      bell(project.user, :coins, project, "Your reward for #{project.title} was released!",
           earned(coins.to_i, gems.to_i), routes.project_path(project))
      loops_project(project, :reward_released, "Review Coins" => coins.to_i)
      Notice.deliver(
        user: project.user, category: :verdict, template: :released, path: routes.project_path(project),
        project: project, coins: coins.to_i, gems: gems.to_i, extra: extra
      )
    end

    def review_returned(review_return)
      review = review_return.hour_review

      Notice.deliver(
        user: review.reviewer, category: :reviewer, template: :review_returned,
        path: routes.review_project_path(review.project),
        project: review.project, reason: review_return.reason
      )
    end

    def unified_message(user, text:, project:, to_reviewer:)
      category = to_reviewer ? :reviewer : :verdict
      path = to_reviewer ? routes.review_project_path(project) : routes.project_path(project)

      unless to_reviewer
        bell(user, :message, project, "A reviewer sent you a message about #{project.title}", text, path)
        loops_project(project, :reviewer_message, "Message Text" => text)
      end
      Notice.deliver(user: user, category: category, template: :unified_message, path: path,
                     project: project, message: text, to_reviewer: to_reviewer)
    end

    def staff_message(user, text:, from:)
      Notification.record!(user: user, actor: from, kind: :message, title: "#{from.display_name} sent you a message",
                           body: text, path: routes.notifications_path)
      LoopsEvent.record!(user, :staff_message, "Message Sender" => from.display_name, "Message Text" => text)
      Notice.deliver(user: user, category: :staff, template: :staff_message, path: routes.notifications_path,
                     from: from, message: text)
    end

    # `paid:` distinguishes "paid now" from "counted, waiting on the verdict"; this is the only place that's said.
    def devlog(devlog, approved:, note: nil, paid: false, extra: [])
      bell(devlog.user, :project, devlog.project,
           "A devlog on #{devlog.project.title} was #{approved ? 'approved' : 'rejected'}", note,
           routes.project_path(devlog.project, anchor: devlog.event&.anchor))
      Notice.deliver(
        user: devlog.user, category: :devlog, template: :devlog,
        path: routes.project_path(devlog.project, anchor: devlog.event&.anchor),
        project: devlog.project, approved: approved, paid: paid, note: note, extra: extra
      )
    end

    def mention(user, by:, path:, text:, where:)
      Notice.deliver(user: user, category: :mention, template: :mention, path: path, by: by, text: text,
                     where: where)
    end

    def grant(entry)
      amount = "#{entry.coins.abs} #{'coin'.pluralize(entry.coins.abs)}"
      title = entry.coins.negative? ? "Your balance went down by #{amount}" : "You got #{amount}!"

      bell(entry.user, :coins, nil, title, entry.reason, routes.coins_path)
      Notice.deliver(user: entry.user, category: :grant, template: :grant, path: routes.coins_path,
                     link_label: "View coin history", entry: entry, balance: entry.user.spendable_coins)
    end

    def order_note(order)
      bell(order.user, :delivery, order, "Update on your #{order.item_name} order", order.external_note,
           routes.shop_order_path(order))
      Notice.deliver(user: order.user, category: :shop, template: :order_note,
                     path: routes.shop_order_path(order), link_label: "View order", order: order)
    end

    def order_placed(order)
      bell(order.user, :delivery, order, "Your #{order.item_name} order is in!", nil,
           routes.shop_order_path(order))
      loops_order(order, :order_placed)
      Notice.deliver(user: order.user, category: :shop, template: :order_placed,
                     path: routes.shop_order_path(order), link_label: "View order", order: order)
    end

    # The fulfiller's note is where tracking numbers and carrier details land, so it goes out in full.
    def order_fulfilled(order)
      loops_order(order, :order_shipped, note: order.external_note)
      Notice.deliver(user: order.user, category: :shop, template: :order_fulfilled,
                     path: routes.shop_order_path(order), link_label: "View order", order: order)
    end

    # The hold reason is for staff only, so neither the message nor the bell row carries it.
    def order_held(order) = order_state(order, :order_held, "Order on hold: #{order.item_name}")

    def order_released(order) = order_state(order, :order_released, "#{order.item_name} is off hold")

    def order_approved(order) = order_state(order, :order_approved, "#{order.item_name} was approved!")

    def order_verified(order) = order_state(order, :order_verified, "Identity verified for #{order.item_name}")

    def order_refunded(order)
      bell(order.user, :delivery, order, "#{order.item_name} was refunded", order.external_note,
           routes.shop_order_path(order))
      loops_order(order, :order_refunded, note: order.external_note)
      Notice.deliver(user: order.user, category: :shop, template: :order_refunded,
                     path: routes.shop_order_path(order), link_label: "View order", order: order)
    end

    def order_rejected(order)
      bell(order.user, :delivery, order, "#{order.item_name} was rejected", order.external_note,
           routes.shop_order_path(order))
      loops_order(order, :order_rejected, note: order.external_note)
      Notice.deliver(user: order.user, category: :shop, template: :order_rejected,
                     path: routes.shop_order_path(order), link_label: "View order", order: order)
    end

    def campaign_step(enrollment, step, next_step:, fork: false, extra: [])
      campaign = enrollment.campaign

      bell(enrollment.user, :campaign, campaign, "You finished a step on #{campaign.title}!", step.descriptor,
           routes.map_region_path(campaign.region_id))
      Notice.deliver(user: enrollment.user, category: :campaign, template: :campaign_step,
                     path: routes.map_region_path(campaign.region_id),
                     campaign: campaign, step: step, next_step: next_step, fork: fork, extra: extra)
    end

    def campaign_complete(enrollment, extra: [])
      campaign = enrollment.campaign

      bell(enrollment.user, :campaign, campaign, "You finished #{campaign.title}!", nil,
           routes.map_region_path(campaign.region_id))
      LoopsEvent.record!(enrollment.user, :campaign_complete, "Campaign Name" => campaign.title,
                                                              "Campaign URL" => url(routes.map_region_path(campaign.region_id)))
      Notice.deliver(user: enrollment.user, category: :campaign, template: :campaign_complete,
                     path: routes.map_region_path(campaign.region_id), campaign: campaign, extra: extra)
    end

    def streak_at_risk(user)
      Notice.deliver(user: user, category: :streak, template: :streak_at_risk, path: routes.overview_path)
    end

    def hackatime_nudge(user)
      remind(user, :project, nil, "Connect Hackatime to count your hours",
             template: :hackatime_nudge, path: routes.profile_settings_path, link_label: "Open settings",
             project: user.projects.real.order(created_at: :desc).first)
    end

    def win_back(user, trigger)
      case trigger.key
      when "hackatime_unlinked"
        # HackatimeNudgeJob covers members who never connected.
        return false unless user.hackatime_access_token.present? && user.hackatime_token_expired?

        remind(user, :project, nil, "Your Hackatime connection expired", template: :hackatime_expired,
               path: routes.settings_path(tab: "profile"), link_label: "Open settings")
      when "lapsed_with_draft"
        project = user.projects.real.draft.order(updated_at: :desc).first or return false
        remind(user, :project, project, "Your draft #{project.title} is waiting",
               template: :win_back_lapsed_with_draft, path: routes.project_path(project),
               link_label: "Open draft", project: project)
      when "circuit_short_hours"
        member = CircuitWeekMember.counted.joins(:circuit_week).includes(circuit_week: :circuit)
                                  .find_by(user: user, circuit_weeks: { starts_on: CircuitWeek.current_starts_on })
        return false if member.nil?

        remind(user, :circuit, member.circuit_week.circuit, "Your circuit's week ends soon",
               template: :win_back_circuit_short_hours, path: routes.circuit_path, link_label: "Check circuit",
               member: member, needed: Setting.current.circuit_threshold_hours)
      when "coins_unspent"
        balance = user.spendable_coins
        remind(user, :coins, nil, "You have #{balance} #{'coin'.pluralize(balance)} to spend in the shop",
               template: :win_back_coins_unspent, path: routes.shop_path, link_label: "Visit shop",
               balance: balance, item: priciest_item_within(balance, user))
      else
        false
      end
    end

    def streak_ended(user, was:)
      Notice.deliver(user: user, category: :streak, template: :streak_ended, path: routes.overview_path,
                     was: was)
    end

    def circuit_invitation_answered(invitation)
      invitee = invitation.invitee.display_name
      title = invitation.accepted? ? "#{invitee} joined #{invitation.circuit.name}" :
                                     "#{invitee} declined the invitation to #{invitation.circuit.name}"
      bell(invitation.inviter, :circuit, invitation, title, nil, routes.circuit_path)
      Notice.deliver(user: invitation.inviter, category: :circuit, template: :circuit_invitation_answered,
                     path: routes.circuit_path, link_label: "Open circuit", invitation: invitation)
    end

    def circuit_invited(invitation)
      Notice.deliver(user: invitation.invitee, category: :circuit, template: :circuit_invited,
                     path: routes.circuit_path, invitation: invitation)
    end

    def circuit_gold(member)
      Notice.deliver(user: member.user, category: :circuit, template: :circuit_gold,
                     path: routes.circuit_path, week: member.circuit_week)
    end

    def circuit_completed(member, coins:)
      Notice.deliver(user: member.user, category: :circuit, template: :circuit_completed,
                     path: routes.circuit_path, week: member.circuit_week, coins: coins)
    end

    private

    # True even when the DM is muted, so the caller's throttle covers the bell row too.
    def remind(user, kind, subject, title, path:, **message)
      bell(user, kind, subject, title, nil, path)
      Notice.deliver(user: user, category: :reminder, path: path, **message)
      true
    end

    def url(path) = "#{Rails.application.config.app_url}#{path}"

    def loops_project(project, key, values = {})
      LoopsEvent.record!(project.user, key, { "Review Project ID" => project.id, "Review Project Title" => project.title,
                                              "Review Project URL" => url(routes.project_path(project)) }.merge(values))
    end

    # The note is always sent, even blank, so an older order's note can't show in this order's email.
    def loops_order(order, key, note: nil)
      LoopsEvent.record!(order.user, key, "Order ID" => order.id, "Order Item Name" => order.item_name,
                                          "Order Total" => order.price_line,
                                          "Order Item Image URL" => order_image_url(order.shop_item),
                                          "Order Note" => note, "Order URL" => url(routes.shop_order_path(order)))
    end

    # The original upload, behind Active Storage's redirect route, which doesn't expire the way a signed URL does.
    def order_image_url(item)
      return routes.rails_blob_url(item.image, host: Rails.application.config.app_url) if item.image.attachment&.persisted?

      url(item.picture)
    end

    # Slack DMs depend on the member's settings and Slack account; the bell row is what every member sees.
    def bell(user, kind, subject, title, body, path)
      Notification.record!(user: user, kind: kind, subject: subject, title: title,
                           body: body.to_s.truncate(280).presence, path: path)
    end

    def order_state(order, template, title)
      bell(order.user, :delivery, order, title, nil, routes.shop_order_path(order))
      loops_order(order, ORDER_STATE_EVENTS[template]) if ORDER_STATE_EVENTS.key?(template)
      Notice.deliver(user: order.user, category: :shop, template: template,
                     path: routes.shop_order_path(order), link_label: "View order", order: order)
    end

    # Coins only, in stock and offered in the member's own region, so the message never names something they can't buy.
    def priciest_item_within(balance, user)
      region = ShopItemRegion.region_for_country(user.country)

      ShopItem.listed.purchasable.with_region_data
              .reject(&:gemmed?).select(&:in_stock?)
              .select { |item| item.price_in(region)&.between?(1, balance) }
              .max_by { |item| item.price_in(region) }
    end

    def earned(coins, gems)
      parts = []
      parts << "+#{coins} #{'coin'.pluralize(coins)}" if coins.positive?
      parts << "+#{gems} #{'gem'.pluralize(gems)}" if gems.positive?
      parts.join(", ").presence
    end

    def removed(coins, gems)
      parts = []
      parts << "#{coins} #{'coin'.pluralize(coins)}" if coins.positive?
      parts << "#{gems} #{'gem'.pluralize(gems)}" if gems.positive?
      "Removed #{parts.join(' and ')}." if parts.any?
    end

    def deliver_standing(user, lines)
      bell(user, :project, nil, "You've earned a new level or badge", lines.join(" "), routes.inventory_path)
      Notice.deliver(user: user, category: :standing, template: :standing, path: routes.inventory_path,
                     lines: lines)
    end

    def standing_lines(user, before)
      lines = []

      if user.level != before.level
        lines << "You're level #{user.level}!"
      end

      earned = user.badges.reject { |badge| before.badge_keys.include?(badge.key) }
      if earned.any?
        lines << "#{'New badge'.pluralize(earned.size)}: #{earned.map(&:name).to_sentence}."
      end

      lines
    end
  end
end
