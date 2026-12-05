# frozen_string_literal: true

class CreateLoopsEvents < ActiveRecord::Migration[8.1]
  def change
    create_table :loops_events do |t|
      t.references :user, null: false, foreign_key: true, index: false
      t.string :key, null: false
      t.jsonb :data, null: false, default: {}
      t.datetime :occurred_at, null: false
      t.timestamps
    end
    add_index :loops_events, %i[user_id key], unique: true
  end
end
