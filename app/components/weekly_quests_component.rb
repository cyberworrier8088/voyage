# frozen_string_literal: true

class WeeklyQuestsComponent < Ui::BaseComponent
  def initialize(user:)
    @user = user
  end

  private

  def tasks = @tasks ||= Quests::Weekly.board(@user)
end
