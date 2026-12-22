# frozen_string_literal: true

module Slack
  # Looks up via the bot's scope, never via OIDC: an unregistered scope there would break sign-in app-wide.
  module Directory
    RETRY_AFTER = 1.day

    def self.slack_id_for(user)
      return user.slack_id if user.slack_id.present?
      return nil unless due_a_lookup?(user)

      refresh!(user)
      user.slack_id
    end

    # `slack_checked_at` is stamped on any answer from Slack; that stamp is the whole rate limiter. A timeout or
    # rate limit raises unstamped so the caller can retry.
    def self.refresh!(user)
      return false unless Client.configured?

      profile = look_up(user)
      user.slack_checked_at = Time.current

      if profile && User.where.not(id: user.id).exists?(slack_id: profile.id)
        Rails.logger.warn("[slack] #{profile.id} already belongs to another user, not linking user #{user.id}")
        user.update_columns(slack_checked_at: user.slack_checked_at)
        return false
      end

      if profile
        user.slack_id = profile.id
        user.time_zone = profile.time_zone if profile.time_zone.present?
        user.avatar_url = profile.avatar_url if profile.avatar_url.present?
      end

      user.save!
      StreaksRefetchJob.perform_later(user.id) if user.saved_change_to_time_zone? && user.hackatime_connected?
      fetch_avatar(user)
      profile.present?
    rescue Client::Unavailable, Client::RateLimited
      raise
    rescue Client::Error => e
      Rails.logger.warn("[slack] lookup failed for user #{user.id}: #{e.message}")
      user.update_columns(slack_checked_at: Time.current)
      false
    end

    def self.fetch_avatar(user)
      return if user.avatar_url.blank? || user.custom_avatar?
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
      user.email.present? && stale?(user)
    end

    def self.due_a_refresh?(user)
      Client.configured? && user.slack_id.present? && stale?(user)
    end

    def self.stale?(user)
      user.slack_checked_at.blank? || user.slack_checked_at < RETRY_AFTER.ago
    end
    private_class_method :stale?

    def self.look_up(user)
      client = Client.new

      return client.info(user.slack_id) if user.slack_id.present?

      id = client.lookup_by_email(user.email)
      id.present? ? client.info(id) : nil
    end
    private_class_method :look_up
  end
end
