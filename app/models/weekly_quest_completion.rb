# frozen_string_literal: true

class WeeklyQuestCompletion < ApplicationRecord
  belongs_to :user

  validates :quest_key, inclusion: { in: ->(_) { Quests::Weekly::TASKS.map(&:key) } }
  validates :week_of, presence: true
end
