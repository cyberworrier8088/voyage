# frozen_string_literal: true

module Usernames
  MIN_LENGTH = 2
  MAX_LENGTH = 30

  FORMAT = /\A[a-z0-9][a-z0-9_-]{#{MIN_LENGTH - 1},#{MAX_LENGTH - 1}}\z/

  HTML_PATTERN = "[A-Za-z0-9][A-Za-z0-9_-]{#{MIN_LENGTH - 1},#{MAX_LENGTH - 1}}"

  SEGMENT = /#{HTML_PATTERN}/

  # Deliberately broad: guards against impersonation (/u/admin) and phishing (/u/settings), not just profanity.
  STAFF = %w[
    admin admins administrator staff team mod mods moderator moderators
    official support help helpdesk security root sysop owner owners
    hackclub hack-club voyage keep cecil reviewer reviewers
  ].freeze

  SITE = %w[
    about account accounts api assets auth billing blog coins contact
    dashboard docs edit faq feed home images legal login logout new news
    privacy profile profiles search settings signin signout signup static
    status terms u user users
  ].freeze

  # Somebody set their username to epstein.. so.... filter :sob:
  PROFANITY = %w[fuck shit ass dick penis fag slut cunt epstein trump bitch piss bastard sex].freeze

  # Computed from routes.routes rather than hand-listed, so a route added later can't become claimable as a username.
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

  def self.profane?(name)
    folded = name.to_s.downcase.delete("-_")
    PROFANITY.any? { |word| folded.include?(word) }
  end

  def self.normalize(name) = name.to_s.strip.downcase.presence

  # Slack handle comes from users.lookupByEmail, never OIDC — that would need an unregistered scope, breaking sign-in for everyone.
  def self.suggest_for(user)
    candidates = [ Slack::Directory.handle_for(user), user.name, "maker" ]
                   .filter_map { |candidate| slug(candidate) }
                   .reject { |candidate| profane?(candidate) }

    available(candidates.first || "maker")
  end

  def self.slug(text)
    slug = text.to_s.downcase.gsub(/[^a-z0-9_-]+/, "-").gsub(/[-_]{2,}/, "-")
                   .delete_prefix("-").delete_prefix("_").first(MAX_LENGTH)
                   .sub(/[-_]+\z/, "")

    slug.length >= MIN_LENGTH ? slug : nil
  end

  # Numeric suffix (not random) so a collision still reads aloud; a unique index backs this against a same-second tie.
  def self.available(base, limit: 50)
    return base unless taken?(base)

    suffixed = (2..limit).lazy.map { |n| "#{base.first(MAX_LENGTH - n.to_s.length)}#{n}" }
                              .find { |candidate| !taken?(candidate) }

    suffixed || "#{base.first(MAX_LENGTH - 12)}#{SecureRandom.hex(5)}"
  end

  # Includes former usernames too, so a shared name can't become someone else's page.
  def self.taken?(name)
    return true if reserved?(name)

    User.where(username: name).exists? || FormerUsername.where(username: name).exists?
  end
end
