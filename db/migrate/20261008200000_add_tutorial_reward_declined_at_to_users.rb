# frozen_string_literal: true

class AddTutorialRewardDeclinedAtToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :tutorial_reward_declined_at, :datetime
  end
end
