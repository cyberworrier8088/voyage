# frozen_string_literal: true

class CreateMessageBoats < ActiveRecord::Migration[8.1]
  def change
    create_table :message_boats do |t|
      t.references :user, null: false, foreign_key: true
      t.string :body, null: false
      t.string :area, null: false
      t.datetime :expires_at, null: false
      t.datetime :removed_at
      t.references :removed_by, foreign_key: { to_table: :users }
      t.integer :likes_count, null: false, default: 0
      t.timestamps
      t.index %i[area expires_at]
    end

    create_table :message_boat_likes do |t|
      t.references :message_boat, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.datetime :created_at, null: false
      t.index %i[message_boat_id user_id], unique: true
    end

    create_table :message_boat_reports do |t|
      t.references :message_boat, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.datetime :created_at, null: false
      t.index %i[message_boat_id user_id], unique: true
    end

    add_index :shell_entries, %i[source_type source_id], unique: true, where: "kind = 1",
              name: "index_shell_entries_on_message_boat_source"
  end
end
