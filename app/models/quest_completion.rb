# frozen_string_literal: true

class QuestCompletion < ApplicationRecord
  belongs_to :user

  validates :quest_key, inclusion: { in: ->(_) { Quests::XP_TASKS.map(&:key) } }
end
