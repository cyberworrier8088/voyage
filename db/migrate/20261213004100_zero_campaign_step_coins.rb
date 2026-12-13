# frozen_string_literal: true

class ZeroCampaignStepCoins < ActiveRecord::Migration[8.1]
  def up
    execute "UPDATE campaign_steps SET coins = 0 WHERE coins <> 0"
  end

  def down; end
end
