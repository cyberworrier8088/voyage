# frozen_string_literal: true

module Onboarding
  class Applicant
    KEY = "onboarding_answers"

    # Guild and portrait are rolled here (not at account creation) so the sheet can't change between what was shown and what gets saved.
    ANSWERS = %w[username experience_level portrait guild shop_region].freeze

    attr_reader :record

    def initialize(session, user = nil)
      @session = session
      @user = user
      @record = user || User.new(bag.slice(*ANSWERS))
    end

    def signed_in? = @user.present?

    def step
      return @user.walkable_onboarding_step if signed_in?

      Onboarding::STEPS.include?(bag["step"]) ? bag["step"] : Onboarding::FIRST_STEP
    end

    def accepted? = bag["accepted"].present?

    def email = bag["email"].to_s

    def start!(email) = write("email" => email.to_s.strip)

    def accept! = write("accepted" => true)

    def skipped? = bag["skipped"].present?

    # A visitor still has to sign in, so only the skip is recorded; an account is finished outright.
    def skip!
      return write("skipped" => true) unless signed_in?

      @user.update_column(:onboarding_skipped_at, Time.current) unless @user.onboarded?
      Onboarding::STEPS.size.times { @user.advance_onboarding! }
    end

    def assign(attrs) = record.assign_attributes(attrs)

    # The random deal is held in the session so it stays the same across reloads until it's saved to an account.
    def avatar_parts
      stored = signed_in? && record.custom_avatar? ? record.avatar_parts : bag["avatar"].presence
      parts = stored || Avatar.random.tap { |random| write("avatar" => random) }
      Avatar.normalize(parts, unlocked: Avatar::ALL_UNLOCKED)
    end

    def save_avatar!(parts)
      return record.save_avatar!(parts) if signed_in?

      write("avatar" => Avatar.normalize(parts, unlocked: Avatar::ALL_UNLOCKED))
    end

    def save(step)
      if signed_in?
        return false unless record.valid?(:"#{step}_step")

        return record.save
      end

      deal
      record.valid?(:"#{step}_step")
      # Strip errors on account-only fields a visitor can't fix at this step.
      record.errors.attribute_names.each do |name|
        record.errors.delete(name) unless ANSWERS.include?(name.to_s)
      end
      return false if record.errors.any?

      write(record.slice(*ANSWERS))
    end

    def advance!
      return @user.advance_onboarding! if signed_in?

      index = Onboarding::STEPS.index(step).to_i
      write("step" => Onboarding::STEPS[index + 1] || Onboarding::LAST_STEP)
    end

    # Only applies to an account that hasn't claimed a username yet, so a stale cookie can't overwrite a finished sheet.
    # Returns the username when somebody else claimed it between the cookie and sign-in; the other answers
    # are still saved so only the username has to be redone.
    def self.apply(session, user)
      bag = session[KEY].presence || {}
      return if user.username.present? || bag.blank?

      answers = bag.slice(*ANSWERS).compact_blank
      answers = answers.except("guild") if user.guild.present?
      answers = answers.except("portrait") if user.portrait.present?
      answers = answers.except("shop_region") if user.country.present?

      lost = nil
      if !user.update(answers) && user.errors.include?(:username)
        lost = user.username
        user.restore_attributes
        user.update(answers.except("username"))
        session[KEY] = bag.except("username")
      end
      user.advance_onboarding! if user.valid?(:character_step) && user.onboarding_character?
      user.save_avatar!(bag["avatar"]) if bag["avatar"].present? && !user.custom_avatar?
      lost
    end

    def self.clear(session) = session.delete(KEY)

    private

    def deal
      record.portrait ||= Onboarding::PORTRAITS.sample
      record.guild ||= Onboarding.random_guild
    end

    def bag = @session[KEY].presence || {}

    def write(attrs)
      @session[KEY] = bag.merge(attrs.stringify_keys)
      true
    end
  end
end
