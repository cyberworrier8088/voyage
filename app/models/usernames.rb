# frozen_string_literal: true

# One file, because the model validation, the pattern the browser checks and
# the suggestion offered all have to agree. A rule in only two of the three is
# a form that rejects what the server would have taken.
module Usernames
  MIN_LENGTH = 2
  MAX_LENGTH = 30

  # Anchored with \A and \z, not ^ and $, which in Ruby match a line rather
  # than the string: "admin\nnotadmin" passes a ^$ pattern.
  FORMAT = /\A[a-z0-9][a-z0-9_-]{#{MIN_LENGTH - 1},#{MAX_LENGTH - 1}}\z/

  # HTML `pattern` is implicitly anchored and matched against the raw value, so
  # it has to accept the capitals `normalize` would fold.
  HTML_PATTERN = "[A-Za-z0-9][A-Za-z0-9_-]{#{MIN_LENGTH - 1},#{MAX_LENGTH - 1}}"

  # Unanchored: a route constraint is matched against one path segment, so a
  # malformed name is a 404 from the routing table rather than a lookup.
  SEGMENT = /#{HTML_PATTERN}/

  # Impersonation is the realistic abuse here, not profanity: /u/admin is a
  # fake staff account and /u/settings is a phishing link. Deliberately broad.
  STAFF = %w[
    admin admins administrator staff team mod mods moderator moderators
    official support help helpdesk security root sysop owner owners
    hackclub hack-club voyage keep aldren reviewer reviewers
  ].freeze

  # `coins` is here rather than in the routed set because the page it named
  # has gone: the standing lives on a person's own page now, and /u/coins
  # would still read as a site page to anybody who followed an old link.
  SITE = %w[
    about account accounts api assets auth billing blog coins contact
    dashboard docs edit faq feed home images legal login logout new news
    privacy profile profiles search settings signin signout signup static
    status terms u user users
  ].freeze

  # Every first path segment the router answers on, computed rather than
  # written by hand, so a route added later cannot become a username.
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

  # Folded down on onboarding, so the unique index is the whole uniqueness
  # rule and /u/Aldren and /u/aldren are one page.
  def self.normalize(name) = name.to_s.strip.downcase.presence

  # The Slack handle first, from the bot's `users.lookupByEmail` and never from
  # OIDC: reaching it through Hack Club Auth would mean an unregistered scope,
  # and one of those takes sign-in down for everybody.
  def self.suggest_for(user)
    candidates = [ Slack::Directory.handle_for(user), user.character_name, user.name, "maker" ]

    available(candidates.filter_map { |candidate| slug(candidate) }.first || "maker")
  end

  # Runs of punctuation collapse rather than surviving as `a__b`, and a leading
  # one is dropped because the first character has to be a letter or a digit.
  def self.slug(text)
    slug = text.to_s.downcase.gsub(/[^a-z0-9_-]+/, "-").gsub(/[-_]{2,}/, "-")
                   .delete_prefix("-").delete_prefix("_").first(MAX_LENGTH)
                   .sub(/[-_]+\z/, "")

    slug.length >= MIN_LENGTH ? slug : nil
  end

  # Numeric rather than random, so a collision still reads out loud. There is a
  # unique index behind this: two people finishing in the same second get the
  # same answer, and the second save fails and is retried.
  def self.available(base, limit: 50)
    return base unless taken?(base)

    suffixed = (2..limit).lazy.map { |n| "#{base.first(MAX_LENGTH - n.to_s.length)}#{n}" }
                              .find { |candidate| !taken?(candidate) }

    suffixed || "#{base.first(MAX_LENGTH - 12)}#{SecureRandom.hex(5)}"
  end

  # Taken by anybody, ever: a shared name must not become somebody else's page.
  def self.taken?(name)
    return true if reserved?(name)

    User.where(username: name).exists? || FormerUsername.where(username: name).exists?
  end
end
