# frozen_string_literal: true

class CreateFollows < ActiveRecord::Migration[8.1]
  def change
    create_table :follows do |t|
      t.references :user, null: false, foreign_key: true
      t.references :followable, polymorphic: true, null: false
      t.datetime :created_at, null: false
    end

    add_index :follows, %i[user_id followable_type followable_id], unique: true
  end
end
