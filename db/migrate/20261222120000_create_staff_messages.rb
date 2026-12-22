# frozen_string_literal: true

class CreateStaffMessages < ActiveRecord::Migration[8.1]
  def change
    create_table :staff_messages do |t|
      t.references :user, null: false, foreign_key: true
      t.references :author, foreign_key: { to_table: :users, on_delete: :nullify }
      t.text :body, null: false
      t.boolean :reply, null: false, default: false
      t.datetime :read_at
      t.timestamps
    end
    add_index :staff_messages, %i[reply read_at]
  end
end
