# frozen_string_literal: true

class AddAvatarPartsToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :avatar_parts, :jsonb, null: false, default: {}
    add_column :users, :slack_user_token, :text
  end
end
