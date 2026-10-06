# frozen_string_literal: true

class CreateWinBackMarks < ActiveRecord::Migration[8.1]
  def change
    create_table :win_back_marks do |t|
      t.references :user, null: false, foreign_key: true, index: false
      t.string :key, null: false
      t.datetime :marked_at, null: false
    end
    add_index :win_back_marks, %i[user_id key], unique: true

    add_column :users, :win_back_messaged_at, :datetime
  end
end
