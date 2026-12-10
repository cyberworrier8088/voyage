class CreatePageActivities < ActiveRecord::Migration[8.1]
  def change
    create_table :page_activities do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.datetime :bucket_at, null: false
      t.string :page, null: false
      t.integer :seconds, null: false, default: 0
    end
    add_index :page_activities, %i[user_id bucket_at page], unique: true
    add_index :page_activities, :bucket_at
  end
end
