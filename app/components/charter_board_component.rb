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

  # Unfinished first, and the order the board handed them over otherwise:
  # `sort_by` is not a stable sort, so the index is in the key rather than
  # trusted to stay put. The pinned first project is first on arrival and has
  # to stay there.
  def board
    @board ||= Charter.board(user).each_with_index
                      .sort_by { |task, index| [ task.complete? ? 1 : 0, index ] }
                      .map(&:first)
  end

  def finished = board.count(&:complete?)

  def tone(task) = task.complete? ? :verdant : :brass

  # The card itself: a link when the task has somewhere to send them, and lit
  # while it is still to do. `--lit` and `--first` are both landmarks for the
  # walkthrough as well as a colour: one is the quest to go and do, the other
  # is the same quest with a tick on it.
  def card_attrs(task)
    classes = [ "plate plate-sunken charter__task" ]
    classes << "charter__task--done" if task.complete?
    classes << "charter__task--first" if task.first?
    classes << "charter__task--lit" if task.door? && !task.complete?

    attrs = { class: classes.join(" ") }
    attrs[:href] = helpers.public_send(task.route) if task.door?
    attrs
  end

  def wrapper_attrs = merge_attrs("plate charter", @options)
end
