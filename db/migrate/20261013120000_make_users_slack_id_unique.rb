# frozen_string_literal: true

class MakeUsersSlackIdUnique < ActiveRecord::Migration[8.1]
  def change
    remove_index :users, :slack_id
    add_index :users, :slack_id, unique: true, where: "slack_id IS NOT NULL"
  end
end
