# frozen_string_literal: true

class RemoveCharacterNameFromUsers < ActiveRecord::Migration[8.1]
  def change
    remove_column :users, :character_name, :string
  end
end
