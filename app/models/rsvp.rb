# frozen_string_literal: true

# An email taken before launch. Signing in with the same email after launch unlocks REWARD.
class Rsvp < ApplicationRecord
  REWARD = "headwear/23"

  normalizes :email, with: ->(email) { email.strip.downcase }

  # Uniqueness is left to the index so create_or_find_by! can absorb a repeat RSVP.
  validates :email, presence: true, format: { with: URI::MailTo::EMAIL_REGEXP }

  after_create_commit { RsvpSyncJob.perform_later(id) }

  def self.reward_layer = REWARD.split("/").first

  def self.reward_name = REWARD.split("/").last

  def self.record!(email, avatar_parts)
    create_or_find_by!(email: email) do |rsvp|
      rsvp.avatar_parts = avatar_parts.present? ? Avatar.normalize(avatar_parts, unlocked: Avatar::ALL_UNLOCKED) : {}
    end
  end

  def self.claim!(user)
    return if user.email.blank?

    rsvp = find_by(email: user.email) or return
    user.unlocks.find_or_create_by!(kind: :avatar_part, key: REWARD) { |unlock| unlock.source = rsvp }
  rescue ActiveRecord::ActiveRecordError => error
    # Runs during sign-in; a failed grant must not lock the member out.
    Rails.error.report(error)
  end
end
