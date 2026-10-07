# frozen_string_literal: true

class AddUniqueIndexToUsersHackatimeUserId < ActiveRecord::Migration[8.1]
  def change
    add_index :users, :hackatime_user_id, unique: true, where: "hackatime_user_id IS NOT NULL"
  end
end
