# frozen_string_literal: true

class CreateShellEntries < ActiveRecord::Migration[8.1]
  def change
    create_table :shell_entries do |t|
      t.references :user, null: false, foreign_key: true, index: false
      t.integer :amount, null: false
      t.integer :kind, null: false
      t.references :source, polymorphic: true, index: false
      t.date :week, null: false
      t.datetime :created_at, null: false
    end
    add_index :shell_entries, [ :user_id, :week ]
    add_index :shell_entries, [ :source_type, :source_id ], unique: true, where: "kind = 0",
                                                            name: "index_shell_entries_on_reward_source"
  end
end
