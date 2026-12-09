# frozen_string_literal: true

class AddUniqueIndexToUsersLapseUserId < ActiveRecord::Migration[8.1]
  def change
    add_index :users, :lapse_user_id, unique: true, where: "lapse_user_id IS NOT NULL"
  end
end
