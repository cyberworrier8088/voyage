# frozen_string_literal: true

class AddSlackJoinRefusedAtToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :slack_join_refused_at, :datetime
  end
end
