# frozen_string_literal: true

# The board on the overworld: two or three standing acts, each with a bar
# under it.
#
# This draws what `Charter` decided; it does not decide anything itself. The
# component's only real judgement is ordering, and it puts the unfinished ones
# first, because the point of the board is the thing that is still to do.
#
# Nothing here is a promise. A task says what it pays in coins, which is a
# number this app has already decided and can honour. It never says what the
# coins are for.
class CharterBoardComponent < Ui::BaseComponent
  def initialize(user:, **options)
    @user = user
    @options = options
  end

  # Absent rather than empty when the catalogue rotates to nothing. There is no
  # honest empty state for a board whose whole job is to hand out work.
  def render? = board.any?

  private

  attr_reader :user

  def board = @board ||= Charter.board(user).sort_by { |task| task.complete? ? 1 : 0 }

  def finished = board.count(&:complete?)

  # Once per task per rotation. Finishing something is news the first time and
  # furniture on the third page load, and the key changes when the board does,
  # so the same task completed in a later round gets its moment again.
  def celebration_key(task) = "charter-#{task.key}-#{Charter.period(user.today)}"

  # Only a completed task carries a beat, and only tier 1: the board is
  # scenery on a page somebody is passing through, and a full hitstop belongs
  # to the ship moment rather than to a bar filling in the corner of a map.
  def beat(task)
    return {} unless task.complete?

    { data: { controller: "impact", impact_tier_value: 1,
              impact_on_connect_value: true,
              impact_once_value: celebration_key(task) } }
  end

  def tone(task) = task.complete? ? :verdant : :brass

  def wrapper_attrs = merge_attrs("plate charter", @options)
end
