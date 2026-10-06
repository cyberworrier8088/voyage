# frozen_string_literal: true

class CreateWeeklyQuestCompletions < ActiveRecord::Migration[8.1]
  def change
    create_table :weekly_quest_completions do |t|
      t.references :user, null: false, foreign_key: true, index: false
      t.string :quest_key, null: false
      t.date :week_of, null: false
      t.datetime :created_at, null: false
    end
    add_index :weekly_quest_completions, %i[user_id quest_key week_of], unique: true,
              name: "index_weekly_quest_completions_on_user_key_and_week"
  end
end
