# frozen_string_literal: true

# The rules for the one string in this app that a stranger types into an
# address bar.
#
# One file, because three things have to agree on them: the model validation,
# the pattern the browser checks before the form is sent, and the suggestion
# made for somebody who has not chosen one. A rule that lives in only two of
# the three is a form that rejects what the server would have taken, or worse.
module Usernames
  MIN_LENGTH = 2
  MAX_LENGTH = 30

  # Letters, digits, hyphen and underscore, starting with a letter or digit.
  # Anchored with \A and \z rather than ^ and $, which in Ruby match a line
  # rather than the string: "admin\nnotadmin" passes a ^$ pattern.
  FORMAT = /\A[a-z0-9][a-z0-9_-]{#{MIN_LENGTH - 1},#{MAX_LENGTH - 1}}\z/

  # The same rule for the browser to check before the form is sent. HTML
  # `pattern` is implicitly anchored and is matched against the raw value, so
  # it has to accept the capitals that `normalize` would have folded.
  HTML_PATTERN = "[A-Za-z0-9][A-Za-z0-9_-]{#{MIN_LENGTH - 1},#{MAX_LENGTH - 1}}"

  # The same rule again for the router, unanchored because a route constraint
  # is matched against one path segment on its own. Every route with a
  # `:username` in it uses this, so a request for /u/what%20is%20this is a 404
  # from the routing table rather than a lookup in a controller.
  SEGMENT = /#{HTML_PATTERN}/

  # Names nobody may take. Impersonation is the realistic abuse here rather
  # than profanity: a profile at /u/admin is a fake staff account, and one at
  # /u/settings is a phishing link that looks like a page of the site.
  #
  # `STAFF` is the judgement call and is deliberately broad. The rest is
  # mechanical.
  STAFF = %w[
    admin admins administrator staff team mod mods moderator moderators
    official support help helpdesk security root sysop owner owners
    hackclub hack-club voyage keep aldren reviewer reviewers
  ].freeze

  # Words that would read as part of the site rather than as a person.
  SITE = %w[
    about account accounts api assets auth billing blog contact dashboard
    docs edit faq feed home images legal login logout new news privacy
    profile profiles search settings signin signout signup static status
    terms u user users
  ].freeze

  # Every first path segment the router actually answers on, so a username can
  # never collide with a real page. Computed once at boot rather than written
  # out by hand, because a route added later would otherwise quietly become
  # available as a username.
  def self.routed
    @routed ||= Rails.application.routes.routes
                     .filter_map { |route| route.path.spec.to_s[%r{\A/([a-z0-9_-]+)}, 1] }
                     .to_set
  end

  def self.reserved
    @reserved ||= (STAFF + SITE).to_set
  end

  def self.reserved?(name)
    name = normalize(name)
    return false if name.blank?

    reserved.include?(name) || routed.include?(name)
  end

  # What is stored, and what a lookup compares against. Everything is folded
  # down on the way in so the unique index is the whole uniqueness rule and
  # `/u/Aldren` and `/u/aldren` are one page rather than two.
  def self.normalize(name) = name.to_s.strip.downcase.presence

  # A name to offer somebody who has not chosen one.
  #
  # The Slack handle first, because it is what they are already called in the
  # place this program lives. It comes from the bot's `users.lookupByEmail`
  # and never from OIDC: reaching it through Hack Club Auth would mean an
  # unregistered scope, and one of those takes sign-in down for everybody.
  #
  # Their character name is the fallback, and a bare `maker` after that, so
  # this always returns something a form can be prefilled with.
  def self.suggest_for(user)
    candidates = [ Slack::Directory.handle_for(user), user.character_name, user.name, "maker" ]

    available(candidates.filter_map { |candidate| slug(candidate) }.first || "maker")
  end

  # Down to the allowed alphabet, then to a legal length. Runs of punctuation
  # collapse rather than surviving as `a__b`, and a leading one is dropped
  # because the first character has to be a letter or a digit.
  def self.slug(text)
    slug = text.to_s.downcase.gsub(/[^a-z0-9_-]+/, "-").gsub(/[-_]{2,}/, "-")
                   .delete_prefix("-").delete_prefix("_").first(MAX_LENGTH)
                   .sub(/[-_]+\z/, "")

    slug.length >= MIN_LENGTH ? slug : nil
  end

  # The first free name in `name`, `name2`, `name3`. Numeric rather than
  # random, so a collision produces something somebody would plausibly have
  # picked and can read out loud.
  #
  # There is still a unique index behind this: two people finishing onboarding
  # in the same second get the same answer here, and the second save fails and
  # is retried rather than being allowed through.
  def self.available(base, limit: 50)
    return base unless taken?(base)

    suffixed = (2..limit).lazy.map { |n| "#{base.first(MAX_LENGTH - n.to_s.length)}#{n}" }
                              .find { |candidate| !taken?(candidate) }

    suffixed || "#{base.first(MAX_LENGTH - 12)}#{SecureRandom.hex(5)}"
  end

  # Taken means taken by anybody, ever: a name somebody has been sharing must
  # not become somebody else's page after they rename.
  def self.taken?(name)
    return true if reserved?(name)

    User.where(username: name).exists? || FormerUsername.where(username: name).exists?
  end
end
