class CreateVisitDays < ActiveRecord::Migration[8.1]
  def change
    create_table :visit_days do |t|
      t.integer :user_id, null: false
      t.date :on, null: false
      t.datetime :created_at, null: false
    end
    add_index :visit_days, [ :user_id, :on ], unique: true
    add_index :visit_days, :on
    add_foreign_key :visit_days, :users
  end
end
