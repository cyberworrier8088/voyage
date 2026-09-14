# frozen_string_literal: true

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
