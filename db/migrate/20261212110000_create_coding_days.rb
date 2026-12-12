# frozen_string_literal: true

class CreateCodingDays < ActiveRecord::Migration[8.1]
  def change
    create_table :coding_days do |t|
      t.references :user, null: false, foreign_key: true
      t.date :on, null: false
      t.integer :seconds, null: false, default: 0
      t.timestamps
    end
    add_index :coding_days, %i[user_id on], unique: true
    add_index :coding_days, :on
  end
end
