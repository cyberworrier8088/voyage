# frozen_string_literal: true

class CreateUnlocks < ActiveRecord::Migration[8.1]
  def change
    create_table :unlocks do |t|
      t.references :user, null: false, foreign_key: true
      t.integer :kind, null: false
      t.string :key, null: false
      t.references :source, polymorphic: true
      t.datetime :created_at, null: false
    end
    add_index :unlocks, %i[user_id kind key], unique: true

    add_column :users, :profile_frame, :string
  end
end
