class AddTutorialRewardToShopItems < ActiveRecord::Migration[8.1]
  def change
    add_column :shop_items, :tutorial_reward, :boolean, default: false, null: false
  end
end
