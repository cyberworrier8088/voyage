# frozen_string_literal: true

# Rank, coins, and how far the next rung is. Shows only earning (coins going
# up), never spending — there's no price or basket wired up yet.
class StandingComponent < Ui::BaseComponent
  def initialize(user:)
    @user = user
  end

  private

  attr_reader :user

  def coins = @coins ||= user.coins

  def rank = user.rank

  def rung = @rung ||= Keep.rung_for(coins)

  def next_name = rung.next_rank&.last
end
