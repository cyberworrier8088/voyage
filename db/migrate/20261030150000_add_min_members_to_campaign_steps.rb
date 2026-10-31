class AddMinMembersToCampaignSteps < ActiveRecord::Migration[8.1]
  def up
    add_column :campaign_steps, :min_members, :integer

    # Actions were saved with kind 0 whatever their step, because the column had no enum to cast the name.
    execute <<~SQL.squish
      UPDATE campaign_step_actions SET kind = campaign_steps.kind
      FROM campaign_steps WHERE campaign_steps.id = campaign_step_actions.campaign_step_id
    SQL
  end

  def down
    remove_column :campaign_steps, :min_members
  end
end
