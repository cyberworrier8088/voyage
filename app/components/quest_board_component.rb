# frozen_string_literal: true

# The board on the home page: two or three standing acts, each with a bar
# under it.
#
# This draws what `Quests` decided; it does not decide anything itself. The
# component's only real judgement is ordering, and it puts the unfinished ones
# first, because the point of the board is the thing that is still to do.
#
# Nothing here is a promise. A task says what it pays in coins, which is a
# number this app has already decided and can honour. It never says what the
# coins are for.
class QuestBoardComponent < Ui::BaseComponent
  # The board draws itself inside a frame so the walkthrough can replace it
  # with a fresh one the moment it finishes. See tour_controller.js.
  FRAME_ID = "quest_board"

  def initialize(user:)
    @user = user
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
    @board ||= Quests.board(user).each_with_index
                      .sort_by { |task, index| [ task.complete? ? 1 : 0, index ] }
                      .map(&:first)
  end

  def finished = board.count(&:complete?)

  def tone(task) = task.complete? ? :verdant : :brass

  # The card itself: a link when the task has somewhere to send them, and lit
  # while it is still to do. `--lit` and `--first` are both landmarks for the
  # walkthrough as well as a colour: one is the quest to go and do, the other
  # is the same quest with a tick on it.
  # One act short of done, on a task that takes more than one. A single-act
  # task is never "close": not started and one to go are the same state there,
  # and lighting up every untouched card would light up the whole board.
  def close?(task) = task.remaining == 1 && task.target > 1

  def card_attrs(task)
    classes = [ "card card-sunken quests__task" ]
    classes << "quests__task--done" if task.complete?
    classes << "quests__task--first" if task.first?
    classes << "quests__task--lit" if task.link? && !task.complete?
    classes << "quests__task--close" if close?(task)

    attrs = { class: classes.join(" ") }
    attrs[:href] = helpers.public_send(task.route) if task.link?
    attrs
  end
end
