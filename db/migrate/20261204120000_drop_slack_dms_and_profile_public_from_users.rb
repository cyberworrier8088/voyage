# frozen_string_literal: true

class DropSlackDmsAndProfilePublicFromUsers < ActiveRecord::Migration[8.1]
  def change
    remove_column :users, :slack_dms, :boolean, default: true, null: false
    remove_column :users, :profile_public, :boolean, default: true, null: false
  end
end
