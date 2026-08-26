# frozen_string_literal: true

# What the bot says, and when. Every method composes one DM and hands it to
# `Notice.deliver`, which is the only thing that enqueues. Three rules:
#
#   Nothing in a DM that is not already on a page. If a sentence here is the
#   only copy of something, the page is missing it.
#
#   One decision, one DM. Four notifications for one act is how somebody mutes
#   the bot.
#
#   Guilt lives in the streak messages and nowhere else, and even there it is
#   one flavour line the information does not depend on.
module Notices
  # `url_helpers` is built to be mixed into a class, so on a plain module it is
  # called through instead. Paths only: the host is SlackDmJob's business.
  def self.routes = Rails.application.routes.url_helpers

  # Badges are compared by key rather than count: two earned at once and one
  # earned twice are different sentences, and a count cannot tell them apart.
  Standing = Data.define(:rank, :badge_keys) do
    def self.take(user)
      new(rank: user.rank, badge_keys: user.badges.pluck(:key).to_set)
    end
  end

  class << self
    # Wraps an act that might move standing and returns the lines describing
    # what moved. Callers with a message of their own append these; callers
    # without one pass `alone:` to let the standing send for itself. The
    # block's value is discarded: the caller already has it.
    def standing_change(user, alone: false)
      before = Standing.take(user)
      yield
      user.reload
      lines = standing_lines(user, before)

      deliver_standing(user, lines) if alone && lines.any?
      lines
    end

    # --- Welcome -------------------------------------------------------------

    # On the way out of onboarding rather than at sign-up, when a DM would
    # point at the form somebody is already filling in.
    def welcome(user)
      Notice.deliver(
        user: user, category: :welcome, path: routes.overview_path,
        text: "Welcome to #{Keep::NAME}, #{user.display_name}. " \
              "Your first act is to ship something: start a submission, " \
              "put a screenshot on it, and ship it to a reviewer."
      )
    end

    # --- Reviews -------------------------------------------------------------

    # The reviewer's words verbatim and in full: a truncated rejection reason
    # sends somebody back to the site angry before they have read it.
    def verdict(project, verdict:, reason:, extra: [], anchor: nil)
      approved = verdict.to_sym == :approved

      lead = if approved
        held = project.integrity_blocking?
        "Your submission #{project.title.inspect} was approved." +
          (held ? " The integrity check on the time tracked has not finished, " \
                  "so nothing is paid out yet. You will hear when it has." : "")
      else
        "Your submission #{project.title.inspect} was rejected. " \
        "It is not finished with, it is back in your hands."
      end

      Notice.deliver(
        user: project.user, category: :verdict,
        path: routes.project_path(project, anchor: anchor),
        text: [ lead, reason.presence&.then { |r| "The reviewer wrote:\n>#{quote(r)}" }, *extra ]
              .compact.join("\n\n")
      )
    end

    # The first half of a verdict landing on its own. Only sent when the
    # reward is still held, because when both halves are in, `released` says
    # so and two DMs about one submission is one too many.
    def integrity_passed(project)
      Notice.deliver(
        user: project.user, category: :verdict, path: routes.project_path(project),
        text: "#{project.title.inspect} passed the integrity check: the time tracked " \
              "against it looks legitimate. A reviewer still has to read the work itself."
      )
    end

    # Both halves are in and the coins are in the ledger. This is the only
    # message that says anything was paid.
    def released(project, coins: nil, gems: nil, extra: [])
      # The gem is named separately because it is not more of the same thing:
      # a reviewer decided the work was good, and that is worth saying.
      paid = []
      paid << "#{coins} coins" if coins.to_i.positive?
      paid << "#{gems} #{'gem'.pluralize(gems.to_i)} for high quality work" if gems.to_i.positive?

      lead = "#{project.title.inspect} is through both stages of review" \
             "#{paid.any? ? ", and #{paid.to_sentence} are yours" : ""}."

      Notice.deliver(
        user: project.user, category: :verdict, path: routes.project_path(project),
        text: [ lead, *extra ].compact.join("\n\n")
      )
    end

    # --- Devlogs -------------------------------------------------------------

    # `paid:` is the difference between the two moments an approved devlog can
    # arrive at: paid now because the submission was already approved, or
    # counted and waiting on the submission's own verdict. Saying which one it
    # is here is the only place the participant would find out.
    def devlog(devlog, approved:, note: nil, paid: false, extra: [])
      anchor = devlog.event&.anchor
      lead = if approved && paid
        "Your devlog on #{devlog.project.title.inspect} was approved, and the coins are yours."
      elsif approved
        "Your devlog on #{devlog.project.title.inspect} was approved. Its coins land " \
        "with the submission, once a reviewer has approved that too."
      else
        "Your devlog on #{devlog.project.title.inspect} was rejected. " \
        "Nothing was taken away, and the next one can go in as soon as you have the hours."
      end

      Notice.deliver(
        user: devlog.user, category: :devlog,
        path: routes.project_path(devlog.project, anchor: anchor),
        text: [ lead, note.presence&.then { |n| "The reviewer wrote:\n>#{quote(n)}" }, *extra ]
              .compact.join("\n\n")
      )
    end

    # --- Admin grants --------------------------------------------------------

    # An amount arriving with no explanation reads as a mistake or a favour.
    # The standing and the trail behind it live on the person's own page now,
    # so that is where the link goes. Nobody without a name is granted coins by
    # hand, but the overview is the fallback rather than a broken path.
    def grant(entry)
      path = entry.user.username.presence&.then { |name| routes.profile_path(name) } ||
             routes.overview_path

      Notice.deliver(
        user: entry.user, category: :grant, path: path,
        text: "#{entry.coins} coins were added to your standing.\n\n" \
              "The reason given:\n>#{quote(entry.reason)}"
      )
    end

    # --- The shop ------------------------------------------------------------

    # The receipt, sent the moment the order exists. The order number leads
    # because it is the one thing the buyer will be asked for if anything
    # goes wrong, and the link goes to the inventory, which is where the
    # order's status will move.
    def order_placed(order)
      Notice.deliver(
        user: order.user, category: :shop, path: routes.inventory_path,
        text: "Order ##{order.id} placed: #{order.quantity} × #{order.item_name} "               "for #{order.price_line}. It ships once it's fulfilled."
      )
    end

    # The placement receipt promises "it ships once it's fulfilled", so the
    # moment it is fulfilled is a moment the buyer hears about.
    def order_fulfilled(order)
      lead = "Order ##{order.id} fulfilled: #{order.quantity} × #{order.item_name} " \
             "is on its way."

      Notice.deliver(
        user: order.user, category: :shop, path: routes.inventory_path,
        text: [ lead, order.external_note.presence&.then { |n| quote(n) } ].compact.join("\n\n")
      )
    end

    def order_refunded(order)
      Notice.deliver(
        user: order.user, category: :shop, path: routes.inventory_path,
        text: "Order ##{order.id} refunded: #{order.price_line} " \
              "is back in your purse."
      )
    end

    # --- Streaks -------------------------------------------------------------
    #
    # The only two messages allowed any guilt, and it is in-world: Aldren is
    # disappointed, the site is not. Irony is the first thing lost across a
    # language barrier, so the joke is one line and the sentence carrying the
    # information is plain enough to work on its own.

    def streak_at_risk(user)
      Notice.deliver(
        user: user, category: :streak, path: routes.overview_path,
        text: "Aldren notes that the forges have been cold today.\n\n" \
              "Your streak is at #{user.streak_days} #{'day'.pluralize(user.streak_days)}. " \
              "Any tracked work today keeps it going."
      )
    end

    def streak_ended(user, was:)
      Notice.deliver(
        user: user, category: :streak, path: routes.overview_path,
        text: "Aldren has crossed a day off the wall.\n\n" \
              "Your streak of #{was} #{'day'.pluralize(was)} has ended. " \
              "Nothing you earned during it was taken back, and the next one starts " \
              "the next day you put work in."
      )
    end

    private

    # For acts with no message of their own carrying them.
    def deliver_standing(user, lines)
      Notice.deliver(user: user, category: :standing, path: routes.inventory_path,
                     text: lines.join("\n"))
    end

    # Empty when nothing moved, which is the normal case.
    def standing_lines(user, before)
      lines = []

      if user.rank != before.rank
        lines << "You are #{user.rank} now."
      end

      earned = user.badges.reject { |badge| before.badge_keys.include?(badge.key) }
      if earned.any?
        lines << "#{'New badge'.pluralize(earned.size)}: #{earned.map(&:name).to_sentence}."
      end

      lines
    end

    # Slack's blockquote is per line, so a paragraph break would drop out of
    # the quote and read as the bot's own words.
    def quote(text) = text.to_s.strip.gsub("\n", "\n>")
  end
end
