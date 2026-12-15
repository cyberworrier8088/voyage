# frozen_string_literal: true

class AddLastNameOverrideToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :last_name_override, :boolean, default: false, null: false
  end
end
