# frozen_string_literal: true

# Rank, coins, and how far the next rung is.
#
# The one place in the app where a total is the headline, so it is also the
# place most at risk of implying something undecided. Every string here is
# about *earning*: coins accumulate and are never shown depleting, there is no
# price, no basket and nothing to spend them on, because there is nothing to
# spend them on yet and saying otherwise would be inventing a reward.
class StandingComponent < Ui::BaseComponent
  def initialize(user:, **options)
    @user = user
    @options = options
  end

  private

  attr_reader :user

  def coins = @coins ||= user.coins

  def rank = user.rank

  # `[threshold, name]` or nil at the top of the track. Nil is a state the
  # template draws rather than an edge case it guards: "nothing further to
  # earn" is a different sentence from "0 to go", and a bar pinned at full
  # forever says the wrong one.
  def next_rank = @next_rank ||= user.next_rank

  def next_threshold = next_rank&.first

  def next_name = next_rank&.last

  def to_go = next_threshold ? next_threshold - coins : 0

  # Measured across the current rung rather than from zero, so the meter
  # answers "how far through this rank" and not "how far through the whole
  # program", which is the question somebody two ranks in actually has.
  def rung_floor
    Keep::RANKS.reverse_each.find { |threshold, _| coins >= threshold }&.first || 0
  end

  def rung_span = next_threshold ? next_threshold - rung_floor : 1

  def rung_progress = next_threshold ? coins - rung_floor : 1

  def wrapper_attrs
    merge_attrs("plate rivets reveal p-5 sm:p-6", @options)
  end
end
