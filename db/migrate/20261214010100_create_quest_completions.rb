# frozen_string_literal: true

class CreateQuestCompletions < ActiveRecord::Migration[8.1]
  def change
    create_table :quest_completions do |t|
      t.references :user, null: false, foreign_key: true, index: false
      t.string :quest_key, null: false
      t.datetime :created_at, null: false
    end
    add_index :quest_completions, [ :user_id, :quest_key ], unique: true
  end
end
