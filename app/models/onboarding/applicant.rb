# frozen_string_literal: true

module Onboarding
  # Onboarding walkthrough state, for a visitor with or without an account.
  # Answers are held in the session cookie until sign-in; `apply` then writes
  # them onto the real account. Both paths hand back a `User` (saved or not),
  # so callers don't need separate signed-in/signed-out logic.
  class Applicant
    KEY = "onboarding_answers"

    # Guild and portrait are rolled here (not at account creation) so the
    # sheet can't change between what was shown and what gets saved.
    ANSWERS = %w[character_name character_class portrait guild].freeze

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

    # Remembered so a sign-in redirect lands past the acceptance screen, not
    # back on it.
    def accepted? = bag["accepted"].present?

    def accept! = write("accepted" => true)

    def assign(attrs) = record.assign_attributes(attrs)

    # Judged only against the rules of the step it is on.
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

    def roll!
      assign(Onboarding.random_character)
      save("character")
    end

    # Only applies to an account with no character yet, so a stale cookie
    # can't overwrite a finished sheet.
    def self.apply(session, user)
      bag = session[KEY].presence || {}
      return if user.character? || bag.blank?

      answers = bag.slice(*ANSWERS).compact_blank
      # Never re-roll an already-assigned guild/portrait.
      answers = answers.except("guild") if user.guild.present?
      answers = answers.except("portrait") if user.portrait.present?

      user.update(answers)
      user.advance_onboarding! if user.valid?(:character_step) && user.onboarding_character?
    end

    def self.clear(session) = session.delete(KEY)

    private

    # What User's callbacks would deal at creation — a visitor has no row
    # yet, but the character step needs a portrait/guild to validate.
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
