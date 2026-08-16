# frozen_string_literal: true

module Slack
  # Where a participant's Slack id and timezone come from.
  #
  # Never from OIDC: reaching a Slack handle through Hack Club Auth would mean
  # an unregistered scope, and one of those takes sign-in down for everybody.
  # The bot already has `users:read.email`.
  #
  # Everything here degrades to nil, which is a log line and never an error a
  # participant sees.
  module Directory
    # How long a failed lookup is believed, so somebody who is not in the
    # workspace does not cost a request per event forever.
    RETRY_AFTER = 1.day

    def self.slack_id_for(user)
      return user.slack_id if user.slack_id.present?
      return nil unless due_a_lookup?(user)

      refresh!(user)
      user.slack_id
    end

    # `slack_checked_at` is stamped whatever happens, including on failure.
    # That stamp is the whole rate limiter.
    def self.refresh!(user)
      return false unless Client.configured?

      profile = look_up(user)
      user.slack_checked_at = Time.current

      if profile
        user.slack_id = profile.id
        # A timezone set in this app is more specific than a Slack profile.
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

    # Only when there is something new to fetch, and after the save, so the job
    # reads a row with the address on it.
    def self.fetch_avatar(user)
      return if user.avatar_url.blank?
      return if user.avatar.attached? && !user.saved_change_to_avatar_url?

      FetchAvatarJob.perform_later(user_id: user.id)
    end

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

    # An id we were handed beats an email match, which beats nothing.
    def self.look_up(user)
      client = Client.new

      return client.info(user.slack_id) if user.slack_id.present?

      id = client.lookup_by_email(user.email)
      id.present? ? client.info(id) : nil
    end
    private_class_method :look_up
  end
end
