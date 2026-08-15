# frozen_string_literal: true

# What the bot actually says, and when.
#
# Every method here composes one DM and hands it to `Notice.deliver`, which is
# the only thing that enqueues. Three rules hold across all of them:
#
#   Nothing in a DM that is not already on a page. A notification is a pointer
#   to something the participant can go and read, never the only place a fact
#   exists. If a sentence here is the only copy of something, the page is
#   missing it.
#
#   One decision, one DM. A ship that crosses a rank and earns two badges is
#   one message. Four notifications for one act is how somebody mutes the bot.
#
#   Guilt lives in the streak messages and nowhere else, and even there it is
#   one flavour line that the information does not depend on. See `streak_*`.
module Notices
  # Paths, on a plain module. `Rails.application.routes.url_helpers` is built to
  # be mixed into a class (it expects the rest of ActionDispatch::Routing::UrlFor
  # alongside it), so it is held here as the object it also is and called
  # through. Paths only: the absolute host is SlackDmJob's business.
  def self.routes = Rails.application.routes.url_helpers

  # What standing looked like before something happened, so the something can
  # say what it changed.
  #
  # Badges are compared by key rather than by count: two earned at once and one
  # earned twice are different sentences, and a count cannot tell them apart.
  Standing = Data.define(:rank, :badge_keys) do
    def self.take(user)
      new(rank: user.rank, badge_keys: user.badges.pluck(:key).to_set)
    end
  end

  class << self
    # Wraps whatever act might move somebody's standing and returns the lines
    # describing what moved. Callers with a message of their own append these;
    # callers without one use `alone:` to let the standing send for itself.
    #
    #   lines = Notices.standing_change(user) { project.approve!(...) }
    #
    # The block's value is discarded on purpose. This is about the user, and
    # the caller already has whatever the block returned.
    def standing_change(user, alone: false)
      before = Standing.take(user)
      yield
      user.reload
      lines = standing_lines(user, before)

      deliver_standing(user, lines) if alone && lines.any?
      lines
    end

    # --- Welcome -------------------------------------------------------------

    # Once, on the way out of onboarding rather than on account creation: at
    # sign-up there is no character, no sheet and nothing to look at, so a DM
    # sent then points at a form somebody is already looking at.
    def welcome(user)
      Notice.deliver(
        user: user, category: :welcome, path: routes.overview_path,
        text: "Welcome to #{Keep::NAME}, #{user.display_name}. " \
              "Your first act is to hand something in: start a submission, " \
              "put a screenshot on it, and ship it to a reviewer."
      )
    end

    # --- Reviews -------------------------------------------------------------

    # The reviewer's own words, verbatim and in full. A truncated rejection
    # reason is the one thing here that would send somebody back to the site
    # angry before they had read it.
    def verdict(project, verdict:, reason:, extra: [])
      approved = verdict.to_sym == :approved

      lead = if approved
        "Your submission #{project.title.inspect} was approved."
      else
        "Your submission #{project.title.inspect} came back with notes. " \
        "It is not finished with, it is back in your hands."
      end

      Notice.deliver(
        user: project.user, category: :verdict, path: routes.project_path(project),
        text: [ lead, reason.presence&.then { |r| "The reviewer wrote:\n>#{quote(r)}" }, *extra ]
              .compact.join("\n\n")
      )
    end

    # --- Devlogs -------------------------------------------------------------

    def devlog(devlog, approved:, note: nil, extra: [])
      lead = if approved
        "Your devlog on #{devlog.project.title.inspect} was counted."
      else
        "Your devlog on #{devlog.project.title.inspect} was not counted. " \
        "Nothing was taken away, and the next one can go in as soon as you have the hours."
      end

      Notice.deliver(
        user: devlog.user, category: :devlog, path: routes.project_path(devlog.project),
        text: [ lead, note.presence&.then { |n| "The reviewer wrote:\n>#{quote(n)}" }, *extra ]
              .compact.join("\n\n")
      )
    end

    # --- Admin grants --------------------------------------------------------

    # The reason is the substance, not a note about it. An amount arriving with
    # no explanation reads as a mistake or a favour, which is exactly what an
    # admin grant must not look like.
    def grant(award)
      Notice.deliver(
        user: award.user, category: :grant, path: routes.skills_path,
        text: "#{award.coins} coins were added to your standing.\n\n" \
              "The reason given:\n>#{quote(award.reason)}"
      )
    end

    # --- Streaks -------------------------------------------------------------
    #
    # The only two messages in the program allowed any guilt, and the register
    # is theatrical and in-world: Aldren is disappointed, the site is not.
    #
    # The real constraint here is language rather than taste. Irony is the first
    # thing lost across a language barrier, and a second-language reader takes a
    # joke literally and simply feels told off. So the joke is one line, the
    # sentence carrying the information is plain, and the message still works
    # for somebody who reads only the plain one.

    def streak_at_risk(user)
      Notice.deliver(
        user: user, category: :streak, path: routes.overview_path,
        text: "Aldren notes that the forges have been cold today.\n\n" \
              "Your run is at #{user.streak_days} #{'day'.pluralize(user.streak_days)}. " \
              "Any tracked work today keeps it going."
      )
    end

    def streak_ended(user, was:)
      Notice.deliver(
        user: user, category: :streak, path: routes.overview_path,
        text: "Aldren has crossed a day off the wall.\n\n" \
              "Your run of #{was} #{'day'.pluralize(was)} has ended. " \
              "Nothing you earned during it was taken back, and the next one starts " \
              "the next day you put work in."
      )
    end

    private

    # A DM about standing on its own, for the acts that have no message of
    # their own carrying them: shipping earns a badge, and shipping itself is
    # something the participant just did on a page they are looking at.
    def deliver_standing(user, lines)
      Notice.deliver(user: user, category: :standing, path: routes.inventory_path,
                     text: lines.join("\n"))
    end

    # The sentences describing what a snapshot moved past. Empty when nothing
    # did, which is the normal case and the reason every caller checks.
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

    # Slack's blockquote is per line, so a reviewer's paragraph break would
    # drop out of the quote and read as the bot's own words.
    def quote(text) = text.to_s.strip.gsub("\n", "\n>")
  end
end
