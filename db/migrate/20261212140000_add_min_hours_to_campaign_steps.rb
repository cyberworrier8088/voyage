# frozen_string_literal: true

class AddMinHoursToCampaignSteps < ActiveRecord::Migration[8.1]
  def up
    add_column :campaign_steps, :min_hours, :integer
    execute "UPDATE campaign_steps SET min_hours = 5 WHERE kind = 0"
  end

  def down
    remove_column :campaign_steps, :min_hours
  end
end
