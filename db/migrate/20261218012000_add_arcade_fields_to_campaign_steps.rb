# frozen_string_literal: true

class AddArcadeFieldsToCampaignSteps < ActiveRecord::Migration[8.1]
  def change
    add_column :campaign_steps, :arcade_game, :string
    add_column :campaign_steps, :arcade_variant, :string
    add_column :campaign_steps, :arcade_target, :integer
    add_column :arcade_runs, :cleared, :integer
  end
end
