# frozen_string_literal: true

class QuestBoardComponent < Ui::BaseComponent
  FRAME_ID = "quest_board"

  def initialize(user:)
    @user = user
  end

  def render? = board.any?

  private

  attr_reader :user

  # `sort_by` isn't stable, so index goes in the key to keep original order.
  def board
    @board ||= Quests.board(user).each_with_index
                      .sort_by { |task, index| [ task.complete? ? 1 : 0, index ] }
                      .map(&:first)
  end

  def finished = board.count(&:complete?)

  def tone(task) = task.complete? ? :green : :gold

  def close?(task) = task.remaining == 1 && task.target > 1

  def card_attrs(task)
    classes = [ "plate plate--sunken quests__task" ]
    classes << "quests__task--done" if task.complete?
    classes << "quests__task--first" if task.first?
    classes << "quests__task--lit" if task.link? && !task.complete?
    classes << "quests__task--close" if close?(task)
    classes << "lift" if task.link?

    attrs = { class: classes.join(" ") }
    attrs[:href] = helpers.public_send(task.route) if task.link?
    attrs[:data] = { controller: "press" } if task.link?
    attrs
  end
end
