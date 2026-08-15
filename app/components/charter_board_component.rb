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

  def tone(task) = task.complete? ? :verdant : :brass

  def wrapper_attrs = merge_attrs("plate charter", @options)
end
