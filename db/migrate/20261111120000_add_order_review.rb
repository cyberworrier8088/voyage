class AddOrderReview < ActiveRecord::Migration[8.1]
  def change
    change_table :shop_orders, bulk: true do |t|
      t.datetime :approved_at
      t.references :approved_by, foreign_key: { to_table: :users }
      t.datetime :held_at
      t.references :held_by, foreign_key: { to_table: :users }
      t.string :hold_reason
      t.datetime :rejected_at
      t.references :rejected_by, foreign_key: { to_table: :users }
    end

    add_column :shop_items, :auto_approve, :boolean, default: false, null: false
    add_column :users, :hca_access_token, :text
    add_column :users, :verification_checked_at, :datetime
  end
end
