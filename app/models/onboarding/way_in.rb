# frozen_string_literal: true

module Onboarding
  # Whoever is walking through the way in, with or without an account.
  #
  # The conversation with Aldren runs before anybody signs in. Nothing a
  # visitor says reaches the database: their answers sit in the encrypted
  # session cookie until they take the quest, which is the point they are sent
  # to Hack Club Auth, and `apply_to` writes them onto the account that comes
  # back. Somebody who never accepts leaves nothing behind but a cookie.
  #
  # Either way this hands out a `User`, saved or unsaved, so the scene, the
  # form and the per-step validations all work against the same object and
  # neither path gets its own rules.
  class WayIn
    KEY = "way_in"

    # What a visitor is allowed to carry in the cookie. The guild and the face
    # are dealt here rather than at sign-up so the recap can say them out loud
    # on the next screen: a character sheet that changes between the screen
    # that showed it and the account that keeps it is a bait and switch.
    ANSWERS = %w[character_name character_class portrait guild].freeze

    attr_reader :record

    def initialize(session, user = nil)
      @session = session
      @user = user
      @record = user || User.new(bag.slice(*ANSWERS))
    end

    def signed_in? = @user.present?

    def step
      return @user.onboarding_step if signed_in?

      Onboarding::STEPS.include?(bag["step"]) ? bag["step"] : Onboarding::FIRST_STEP
    end

    # Taking the quest is the one thing a visitor cannot do without an account,
    # so this is remembered rather than acted on: they say yes, go and sign in,
    # and come back to the screen that follows the yes instead of to the offer
    # again.
    def accepted? = bag["accepted"].present?

    def accept! = write("accepted" => true)

    def assign(attrs) = record.assign_attributes(attrs)

    # Saved in the context named for the step, so a half-built character is
    # judged only against the rules of the step it is on.
    def save(step)
      if signed_in?
        return false unless record.valid?(:"#{step}_step")

        return record.save
      end

      deal
      record.valid?(:"#{step}_step")
      # A visitor has no account, so everything an account needs is missing and
      # none of it is theirs to fix. Only the answers they were actually asked
      # for are allowed to hold the screen shut.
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

    # Rolling the character, which a visitor may do as often as anybody else.
    def roll!
      assign(Onboarding.random_character)
      save("character")
    end

    # Whatever a visitor said before they had somewhere to keep it, written
    # onto the account that just came back from Hack Club Auth.
    #
    # Only onto an account that has not built a character yet: somebody who
    # signed out mid-flow and walked in again keeps the sheet they already
    # have, and a stale cookie can never rewrite a finished one.
    def self.apply(session, user)
      bag = session[KEY].presence || {}
      return if user.character? || bag.blank?

      answers = bag.slice(*ANSWERS).compact_blank
      # The guild and the face are dealt once and never re-rolled, so the
      # account's own keep priority over anything the cookie is carrying.
      answers = answers.except("guild") if user.guild.present?
      answers = answers.except("portrait") if user.portrait.present?

      user.update(answers)
      user.advance_onboarding! if user.valid?(:character_step) && user.onboarding_character?
    end

    def self.clear(session) = session.delete(KEY)

    private

    # What `User`'s own callbacks would deal at creation. A visitor has no row
    # to hang them off yet, and the character step will not validate without a
    # face, so they are dealt here and carried in the cookie until there is.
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
