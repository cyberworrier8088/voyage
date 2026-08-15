# frozen_string_literal: true

module Slack
  # Where a participant's Slack id and timezone come from.
  #
  # Never from OIDC. Reaching a Slack handle through Hack Club Auth would mean
  # asking for a scope this app is not registered for, and one unregistered
  # scope does not degrade sign-in, it takes sign-in down for everybody. The
  # bot already has `users:read.email`, so the lookup happens here.
  #
  # Everything in this file degrades to nil. Not in the workspace, lookup
  # failed, no token configured: the answer is "we cannot reach this person",
  # which is a log line and never an error a participant sees.
  module Directory
    # How long a failed lookup is believed. Somebody who is genuinely not in
    # the workspace would otherwise be looked up again on every notification,
    # which is a request per event per participant for no result.
    RETRY_AFTER = 1.day

    # The Slack id for this user, looking it up once if we have never managed
    # to. Returns nil when they cannot be reached.
    def self.slack_id_for(user)
      return user.slack_id if user.slack_id.present?
      return nil unless due_a_lookup?(user)

      refresh!(user)
      user.slack_id
    end

    # Ask the workspace who this is, and take the timezone while we are there.
    #
    # `slack_checked_at` is stamped whatever happens, including on failure.
    # That stamp is the whole rate limiter: without it, an account that is not
    # in the workspace costs one API call per event forever.
    def self.refresh!(user)
      return false unless Client.configured?

      profile = look_up(user)
      user.slack_checked_at = Time.current

      if profile
        user.slack_id = profile.id
        # Only when we do not already have one. A participant who set their own
        # timezone in this app has said something more specific than their
        # Slack profile does, and the bot must not overwrite it.
        user.time_zone = profile.time_zone if user.time_zone.blank? && profile.time_zone.present?
        user.avatar_url = profile.avatar_url if profile.avatar_url.present?
      end

      user.save!
      fetch_avatar(user)
      profile.present?
    rescue Client::Error => e
      # A broken token or a Slack outage is not this user's problem. Stamp it
      # so the next event does not immediately try again, log it, move on.
      Rails.logger.warn("[slack] lookup failed for user #{user.id}: #{e.message}")
      user.update_columns(slack_checked_at: Time.current)
      false
    end

    # Off to FetchAvatarJob, but only when there is something new to fetch: an
    # address we already hold the picture for is not worth a round trip to
    # somebody else's CDN on every notification this participant causes.
    #
    # Called after the save, so the job reads a row with the address on it.
    def self.fetch_avatar(user)
      return if user.avatar_url.blank?
      return if user.avatar.attached? && !user.saved_change_to_avatar_url?

      FetchAvatarJob.perform_later(user_id: user.id)
    end

    # The handle to seed a username from, or nil. Phase 6's default username
    # comes from here.
    def self.handle_for(user)
      id = slack_id_for(user)
      return nil if id.blank?

      Client.new.info(id)&.handle
    rescue Client::Error => e
      Rails.logger.warn("[slack] info failed for user #{user.id}: #{e.message}")
      nil
    end

    def self.due_a_lookup?(user)
      return false if user.email.blank?

      user.slack_checked_at.blank? || user.slack_checked_at < RETRY_AFTER.ago
    end

    # Two ways in, in order of how much we already know. An id we were handed
    # by Hack Club Auth is better than an email match, and an email match is
    # better than nothing.
    def self.look_up(user)
      client = Client.new

      return client.info(user.slack_id) if user.slack_id.present?

      id = client.lookup_by_email(user.email)
      id.present? ? client.info(id) : nil
    end
    private_class_method :look_up
  end
end
