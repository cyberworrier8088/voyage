# frozen_string_literal: true

class WeeklyQuestsComponent < Ui::BaseComponent
  def initialize(user:)
    @user = user
  end

  private

  def tasks = @tasks ||= Quests::Weekly.board(@user)

  def reset_hint
    helpers.reset_hint(Quests::Weekly.resets_at(@user), zone: @user.time_zone_or_default,
                                                        id: "hint-weekly-reset", label: "Weekly reset")
  end
end
