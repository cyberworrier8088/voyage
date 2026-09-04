# frozen_string_literal: true

# Positions are renumbered from row order in the admin form, so a reorder
# swaps values inside one save; a unique index would reject the intermediate
# state. Distinctness is validated on Campaign instead.
class RemoveUniquePositionIndexFromCampaignSteps < ActiveRecord::Migration[8.1]
  def change
    remove_index :campaign_steps, [ :campaign_id, :position ], unique: true
    add_index :campaign_steps, [ :campaign_id, :position ]
  end
end
