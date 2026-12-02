# frozen_string_literal: true

class AddNpcToCampaigns < ActiveRecord::Migration[8.1]
  def change
    add_column :campaigns, :npc_name, :string
    add_column :campaigns, :lore_finish, :text
    add_column :campaign_paths, :npc_name, :string
  end
end
