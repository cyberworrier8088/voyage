# frozen_string_literal: true

# Who a reviewer is about to write to, in one compact strip.
#
# The value here is tone, not judgement. A first submission and a twelfth
# deserve differently-worded rejections, and the difference between "this is
# your first go, here is what to fix" and "you know this one" is the difference
# between somebody trying again and somebody leaving. Without this the reviewer
# is guessing.
#
# It is deliberately beside the verdict controls and not above the work: the
# work is what is being judged, and a standing readout over the top of it
# invites judging the participant instead. It is also deliberately small:
# rank, coins, ships, streak, and whatever they chose to show off. Nothing here
# is a score to review against.
class ParticipantStandingComponent < Ui::BaseComponent
  def initialize(user:, **options)
    @user = user
    @options = options
  end

  private

  attr_reader :user

  def coins = @coins ||= user.coins

  def ships = @ships ||= LedgerEntry.where(user: user, kind: :shipped).count

  def streak = user.streak_days

  # What they picked, not what they have most of. The choice is the point: it
  # is the one thing on this panel the participant wrote themselves.
  def pinned = @pinned ||= user.badges.pinned.to_a

  def first_timer? = ships <= 1

  def wrapper_attrs = merge_attrs("space-y-3", @options)
end
