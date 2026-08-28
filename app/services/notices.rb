# frozen_string_literal: true

# Composes Slack DM copy; every method hands its text to `Notice.deliver`,
# the only thing that enqueues. Rules: nothing in a DM that isn't already on
# a page, one DM per decision, and guilt/flavor text stays confined to the
# streak messages.
module Notices
  # Paths only — host is SlackDmJob's business.
  def self.routes = Rails.application.routes.url_helpers

  # Badges compared by key, not count, since a count can't distinguish two
  # earned at once from one earned twice.
  Standing = Data.define(:rank, :badge_keys) do
    def self.take(user)
      new(rank: user.rank, badge_keys: user.badges.pluck(:key).to_set)
    end
  end

  class << self
    # Returns the lines describing standing changes from the block. Callers
    # with their own message append these; pass `alone:` to send them as
    # their own DM instead.
    def standing_change(user, alone: false)
      before = Standing.take(user)
      yield
      user.reload
      lines = standing_lines(user, before)

      deliver_standing(user, lines) if alone && lines.any?
      lines
    end

    # --- Welcome -------------------------------------------------------------

    # Sent on the way out of onboarding, not at sign-up (which would point at
    # a form the user is already filling in).
    def welcome(user)
      Notice.deliver(
        user: user, category: :welcome, path: routes.overview_path,
        text: "Welcome to #{Keep::NAME}, #{user.display_name}. " \
              "Your first act is to ship something: start a submission, " \
              "put a screenshot on it, and ship it to a reviewer."
      )
    end

    # --- Reviews -------------------------------------------------------------

    # Reviewer's words sent verbatim and in full, never truncated.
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

    # Only sent when the reward is still held — once both halves are in,
    # `released` covers it, so this avoids sending two DMs for one submission.
    def integrity_passed(project)
      Notice.deliver(
        user: project.user, category: :verdict, path: routes.project_path(project),
        text: "#{project.title.inspect} passed the integrity check: the time tracked " \
              "against it looks legitimate. A reviewer still has to read the work itself."
      )
    end

    # The only message that says anything was paid.
    def released(project, coins: nil, gems: nil, extra: [])
      # Gems named separately from coins: they signal a quality bonus, not
      # just more of the same currency.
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

    # `paid:` distinguishes "paid now" (submission already approved) from
    # "counted, waiting on the submission's verdict" — this DM is the only
    # place the participant learns which.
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

    # Links to the profile page, falling back to overview if the user has no
    # username yet (shouldn't happen for a manual grant, but avoids a
    # broken link if it does).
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

    # Order number leads since it's what support will ask for if anything
    # goes wrong.
    def order_placed(order)
      Notice.deliver(
        user: order.user, category: :shop, path: routes.inventory_path,
        text: "Order ##{order.id} placed: #{order.quantity} × #{order.item_name} "               "for #{order.price_line}. It ships once it's fulfilled."
      )
    end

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
    # The only two messages allowed guilt, kept in-world (Aldren, not the
    # site, is disappointed) and one line, since the information sentence
    # must stand on its own if the joke doesn't land.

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
