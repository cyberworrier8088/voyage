# frozen_string_literal: true

# Rank, coins, and how far the next rung is.
#
# The one place in the app where a total is the headline, so it is also the
# place most at risk of implying something undecided. Every string here is
# about *earning*: coins accumulate and are never shown depleting, there is no
# price, no basket and nothing to spend them on, because there is nothing to
# spend them on yet and saying otherwise would be inventing a reward.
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
