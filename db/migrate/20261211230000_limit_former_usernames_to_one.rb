# frozen_string_literal: true

class LimitFormerUsernamesToOne < ActiveRecord::Migration[8.1]
  def up
    add_column :users, :username_changed_at, :datetime

    execute <<~SQL
      DELETE FROM former_usernames
      WHERE id NOT IN (SELECT MAX(id) FROM former_usernames GROUP BY user_id)
    SQL

    remove_index :former_usernames, :user_id
    add_index :former_usernames, :user_id, unique: true
  end

  def down
    remove_index :former_usernames, :user_id
    add_index :former_usernames, :user_id
    remove_column :users, :username_changed_at
  end
end
