# frozen_string_literal: true

# Context for tone, not judgement (a first submission vs. a twelfth reads
# differently), placed beside the verdict controls rather than above the
# work so it doesn't invite judging the participant instead of the submission.
class ParticipantStandingComponent < Ui::BaseComponent
  def initialize(user:)
    @user = user
  end

  private

  attr_reader :user

  def coins = @coins ||= user.coins

  def ships = @ships ||= LedgerEntry.where(user: user, kind: :shipped).count

  def streak = user.streak_days

  def first_timer? = ships <= 1
end
