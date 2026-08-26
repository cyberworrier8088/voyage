# frozen_string_literal: true

module Onboarding
  # Whoever is walking through onboarding, with or without an account.
  #
  # Nothing a visitor says reaches the database: answers sit in the encrypted
  # session cookie until they take the quest and sign in, and `apply` writes
  # them onto the account that comes back. Either way this hands out a `User`,
  # saved or unsaved, so neither path gets its own rules.
  class Applicant
    KEY = "onboarding_answers"

    # The guild and the face are dealt here rather than at sign-up, so a sheet
    # cannot change between the screen that showed it and the account that
    # keeps it.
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

    # Remembered rather than acted on, so somebody comes back from signing in
    # to the screen after the yes rather than to the offer again.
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
      # A visitor has no account, so everything an account needs is missing and
      # none of it is theirs to fix.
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

    # Only onto an account with no character yet, so a stale cookie can never
    # rewrite a finished sheet.
    def self.apply(session, user)
      bag = session[KEY].presence || {}
      return if user.character? || bag.blank?

      answers = bag.slice(*ANSWERS).compact_blank
      # Dealt once and never re-rolled, so the account's own win.
      answers = answers.except("guild") if user.guild.present?
      answers = answers.except("portrait") if user.portrait.present?

      user.update(answers)
      user.advance_onboarding! if user.valid?(:character_step) && user.onboarding_character?
    end

    def self.clear(session) = session.delete(KEY)

    private

    # What `User`'s callbacks deal at creation. A visitor has no row yet and
    # the character step will not validate without a face.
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
