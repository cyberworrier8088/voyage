# frozen_string_literal: true

class AddMutedNotificationKindsToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :muted_notification_kinds, :string, array: true, default: [], null: false
  end
end
