class AddPrizeItemsToCampaignSteps < ActiveRecord::Migration[8.1]
  def up
    add_reference :campaign_steps, :prize_item, foreign_key: { to_table: :shop_items }
    add_reference :campaign_step_completions, :reward_order, foreign_key: { to_table: :shop_orders }
    add_column :campaign_step_completions, :reward_declined_at, :datetime

    # Merch rewards were built as hidden items; status 3 is campaign_only.
    execute <<~SQL.squish
      UPDATE shop_items SET status = 3
      WHERE status = 2 AND id IN (SELECT reward_item_id FROM campaigns WHERE reward_item_id IS NOT NULL)
    SQL
  end

  def down
    execute "UPDATE shop_items SET status = 2 WHERE status = 3"
    remove_column :campaign_step_completions, :reward_declined_at
    remove_reference :campaign_step_completions, :reward_order, foreign_key: { to_table: :shop_orders }
    remove_reference :campaign_steps, :prize_item, foreign_key: { to_table: :shop_items }
  end
end
